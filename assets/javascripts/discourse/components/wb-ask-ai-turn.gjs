import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { concat } from "@ember/helper";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import DButton from "discourse/ui-kit/d-button";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import { formatElapsed } from "../services/wb-ask-ai.js";

const ICONS = {
  working: "far-clock",
  answered: "check",
  stopped: "pause",
  failed: "triangle-exclamation",
};
const FAILURE_REASONS = [
  "quota",
  "gateway_unavailable",
  "busy",
  "not_allowed",
  "error",
];

// The plaque of a bot turn under the post being answered.
export default class WbAskAiTurn extends Component {
  @service wbAskAi;

  @tracked now = Date.now();

  // The timer ticks only while it is on screen.
  tick = modifier(() => {
    const interval = setInterval(() => (this.now = Date.now()), 1000);
    return () => clearInterval(interval);
  });

  get post() {
    return this.args.outletArgs.post;
  }

  get turn() {
    return this.wbAskAi.turns.get(this.post.id);
  }

  get timedOut() {
    const silence =
      Math.max(this.now, this.turn.updatedAt) - this.turn.updatedAt;
    return silence > this.wbAskAi.turnTimeoutMs;
  }

  get state() {
    const event = this.turn.event;
    if (event === "answered") {
      return "answered";
    }
    if (event === "failed" || event === "rejected") {
      return "failed";
    }
    if (event === "stopped") {
      return "stopped";
    }
    return this.timedOut ? "failed" : "working";
  }

  get working() {
    return this.state === "working";
  }

  get icon() {
    return ICONS[this.state];
  }

  get title() {
    switch (this.state) {
      case "answered":
        return i18n("wb_ask_ai.turn.answered");
      case "stopped":
        return i18n("wb_ask_ai.turn.stopped");
      case "failed":
        return i18n(`wb_ask_ai.turn.reasons.${this.failureReason}`);
    }
    if (this.turn.stopping) {
      return i18n("wb_ask_ai.turn.stopping");
    }
    if (this.turn.event === "queued") {
      return i18n("wb_ask_ai.turn.queued");
    }
    if (this.turn.event === "finished") {
      return i18n("wb_ask_ai.turn.finishing");
    }
    return i18n("wb_ask_ai.turn.working");
  }

  get failureReason() {
    const event = this.turn.event;
    if (event !== "failed" && event !== "rejected") {
      return "timeout";
    }
    return FAILURE_REASONS.includes(this.turn.reason)
      ? this.turn.reason
      : "error";
  }

  // Comes from the gateway: rendered as text, never as HTML.
  get detail() {
    return this.working && !this.turn.stopping ? this.turn.text : null;
  }

  get elapsed() {
    const now = Math.max(this.now, this.turn.updatedAt);
    return i18n("wb_ask_ai.turn.elapsed", {
      time: formatElapsed(now - this.turn.since),
    });
  }

  get canStop() {
    if (!this.working || this.turn.stopping || this.turn.event === "finished") {
      return false;
    }
    return this.wbAskAi.canStop(this.turn);
  }

  get replyUrl() {
    const number = this.turn.replyPostNumber;
    if (this.state !== "answered" || !number) {
      return null;
    }
    return `${this.post.topic.url}/${number}`;
  }

  get canRetry() {
    const gaveUp = this.state === "failed" && this.failureReason === "timeout";
    return this.wbAskAi.canRetry(this.post, gaveUp);
  }

  @action
  retry() {
    this.wbAskAi.ask(this.post);
  }

  @action
  stop() {
    this.wbAskAi.stop(this.post);
  }

  <template>
    {{#if this.turn}}
      <div class={{dConcatClass "wb-ask-ai-turn" (concat "--" this.state)}}>
        <span class="wb-ask-ai-turn__icon">{{dIcon this.icon}}</span>
        <div class="wb-ask-ai-turn__body">
          <div class="wb-ask-ai-turn__title" role="status">{{this.title}}</div>
          {{#if this.detail}}
            <div class="wb-ask-ai-turn__detail">{{this.detail}}</div>
          {{/if}}
          {{#if this.working}}
            <div class="wb-ask-ai-turn__elapsed" {{this.tick}}>
              {{this.elapsed}}
            </div>
          {{/if}}
        </div>
        <div class="wb-ask-ai-turn__actions">
          {{#if this.canStop}}
            <DButton
              class="btn-default wb-ask-ai-turn__stop"
              @action={{this.stop}}
              @label="wb_ask_ai.turn.stop"
            />
          {{/if}}
          {{#if this.replyUrl}}
            <DButton
              class="btn-default wb-ask-ai-turn__go"
              @href={{this.replyUrl}}
              @label="wb_ask_ai.turn.go_to_answer"
            />
          {{/if}}
          {{#if this.canRetry}}
            <DButton
              class="btn-default wb-ask-ai-turn__retry"
              @action={{this.retry}}
              @label="wb_ask_ai.turn.retry"
            />
          {{/if}}
        </div>
      </div>
    {{/if}}
  </template>
}
