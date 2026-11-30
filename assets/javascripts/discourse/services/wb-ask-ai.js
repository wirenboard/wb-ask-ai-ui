import { tracked } from "@glimmer/tracking";
import { trackedMap } from "@ember/reactive/collections";
import Service, { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { bind } from "discourse/lib/decorators";

const CHANNEL_PREFIX = "/wb-ask-ai-link/topic/";
const DEFAULT_TURN_MINUTES = 15;
const RETRYABLE_EVENTS = ["failed", "rejected"];

// "mm:ss"; minutes go past 59 rather than adding hours.
export function formatElapsed(ms) {
  const seconds = Math.max(0, Math.floor(ms / 1000));
  const pad = (number) => String(number).padStart(2, "0");
  return `${pad(Math.floor(seconds / 60))}:${pad(seconds % 60)}`;
}

export default class WbAskAi extends Service {
  @service currentUser;
  @service messageBus;
  @service siteSettings;

  @tracked consentPostId = null;
  @tracked consentSavedPostId = null;
  @tracked consentAsked = false;

  turns = trackedMap();

  #topicId = null;

  get available() {
    return (
      this.siteSettings.wb_ask_ai_enabled === true &&
      this.siteSettings.wb_ask_ai_link_enabled === true
    );
  }

  get buttonCategoryIds() {
    return this.#idList(this.siteSettings.wb_ask_ai_button_categories);
  }

  // The server keeps a turn this long; the client gives up then too.
  get turnTimeoutMs() {
    const minutes =
      this.siteSettings.wb_ask_ai_link_request_ttl_minutes ||
      DEFAULT_TURN_MINUTES;
    return minutes * 60 * 1000;
  }

  watch(topic) {
    this.unwatch();
    this.#topicId = topic.id;
    this.consentPostId = topic.wb_ask_ai_link_consent_post_id ?? null;
    for (const record of topic.wb_ask_ai_link_turns || []) {
      const since = Date.parse(record.queued_at || record.started_at);
      this.receive({ ...record.event, since: Math.min(since, Date.now()) });
    }
    this.messageBus.subscribe(
      this.#channel(topic.id),
      this.receive,
      topic.wb_ask_ai_link_message_bus_last_id ?? -1
    );
  }

  unwatch(topic) {
    if (!this.#topicId || (topic && topic.id !== this.#topicId)) {
      return;
    }
    this.messageBus.unsubscribe(this.#channel(this.#topicId), this.receive);
    this.#topicId = null;
    this.turns.clear();
    this.consentPostId = null;
    this.consentSavedPostId = null;
    this.consentAsked = false;
  }

  // Mirrors the server checks as far as the client knows; the server checks again.
  canAsk(post) {
    const topic = post?.topic;
    if (!this.available || !this.currentUser || !topic) {
      return false;
    }
    if (post.post_number !== 1 || post.user_id !== this.currentUser.id) {
      return false;
    }
    if (topic.archetype !== "regular" || topic.closed || topic.archived) {
      return false;
    }
    if (post.hidden || post.deleted_at || topic.wb_ask_ai_link_answered) {
      return false;
    }
    const categoryIds = this.buttonCategoryIds;
    if (categoryIds.length && !categoryIds.includes(topic.category_id)) {
      return false;
    }
    return !this.turns.has(post.id);
  }

  // A stop by the gateway leaves the post busy until its partial answer lands; a turn the client
  // gave up on is gone on the server too.
  canRetry(post, gaveUp = false) {
    const turn = this.turns.get(post?.id);
    if (
      !turn ||
      post.post_number !== 1 ||
      post.user_id !== this.currentUser?.id
    ) {
      return false;
    }
    return (
      gaveUp ||
      RETRYABLE_EVENTS.includes(turn.event) ||
      (turn.event === "stopped" && !turn.requestId)
    );
  }

  // The same rule as the stop route: the author of the post or wb_ask_ai_link_stop_groups.
  canStop(turn) {
    if (!this.currentUser) {
      return false;
    }
    return (
      this.currentUser.id === turn.userId ||
      this.currentUser.wb_ask_ai_link_stops_others === true
    );
  }

  @bind
  receive(data) {
    if (data.event === "consent_required") {
      if (data.user_id === this.currentUser?.id) {
        this.consentPostId = data.post_id;
      }
      return;
    }

    const previous = this.turns.get(data.post_id);
    // answered is the last event of a turn for the plaque; late gateway events change nothing.
    if (previous?.event === "answered" && data.event !== "queued") {
      return;
    }
    if (data.event === "rejected" && data.reason === "already_answered") {
      this.turns.delete(data.post_id);
      return;
    }

    const now = Date.now();
    const turn = {
      ...previous,
      postId: data.post_id,
      userId: data.user_id ?? previous?.userId,
      requestId: data.request_id || previous?.requestId,
      event: data.event,
      stopping: previous?.stopping && data.event !== "stopped",
      updatedAt: now,
    };
    if (data.event === "queued") {
      Object.assign(turn, {
        since: data.since || now,
        text: null,
        requestId: null,
        stopping: false,
      });
    } else if (data.event === "started") {
      turn.since = previous?.since || data.since || now;
    } else if (data.event === "status" || data.event === "warning") {
      turn.text = data.text;
    } else if (data.event === "answered") {
      turn.replyPostNumber = data.reply_post_number;
    } else if (RETRYABLE_EVENTS.includes(data.event)) {
      turn.reason = data.reason;
    }
    turn.since ||= data.since || now;
    this.turns.set(data.post_id, turn);
  }

  async ask(post) {
    const askedAt = Date.now();
    try {
      const result = await ajax(`/wb-ask-ai-link/posts/${post.id}/ask.json`, {
        type: "POST",
      });
      this.consentPostId = null;
      const current = this.turns.get(post.id);
      // The channel may have brought this turn's events before the response did.
      if (!result.already && (!current || current.updatedAt < askedAt)) {
        this.receive({
          event: "queued",
          post_id: post.id,
          user_id: post.user_id,
        });
      }
    } catch (error) {
      if (error.jqXHR?.responseJSON?.extras?.consent_required) {
        this.consentPostId = post.id;
        return;
      }
      popupAjaxError(error);
    }
  }

  async stop(post) {
    const turn = this.turns.get(post.id);
    if (!turn) {
      return;
    }
    this.turns.set(post.id, { ...turn, stopping: true });
    try {
      await ajax(`/wb-ask-ai-link/posts/${post.id}/stop.json`, {
        type: "POST",
      });
    } catch (error) {
      const current = this.turns.get(post.id);
      if (current) {
        this.turns.set(post.id, { ...current, stopping: false });
      }
      popupAjaxError(error);
    }
  }

  // The link sends a dialog post that waited by itself; the button post is asked from here.
  async giveConsent(post) {
    let result;
    try {
      result = await ajax("/wb-ask-ai-link/consent.json", {
        type: "POST",
        data: {
          version: this.siteSettings.wb_ask_ai_link_consent_version,
          post_id: post.id,
        },
      });
    } catch (error) {
      popupAjaxError(error);
      return false;
    }
    this.consentPostId = null;
    this.consentSavedPostId = post.id;
    this.consentAsked = result?.asked === true;
    if (!this.consentAsked && this.canAsk(post)) {
      await this.ask(post);
    }
    return true;
  }

  cancelConsent() {
    this.consentPostId = null;
  }

  #channel(topicId) {
    return `${CHANNEL_PREFIX}${topicId}`;
  }

  #idList(setting) {
    return (setting || "").split("|").filter(Boolean).map(Number);
  }
}
