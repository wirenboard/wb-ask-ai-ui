import { getOwner } from "@ember/owner";
import { setupTest } from "ember-qunit";
import { module, test } from "qunit";
import { formatElapsed } from "discourse/plugins/wb-ask-ai-ui/discourse/services/wb-ask-ai";

module("Unit | Service | wb-ask-ai", function (hooks) {
  setupTest(hooks);

  hooks.beforeEach(function () {
    const owner = getOwner(this);
    const author = owner
      .lookup("service:store")
      .createRecord("user", { id: 7 });
    owner.unregister("service:current-user");
    owner.register("service:current-user", author, { instantiate: false });

    this.service = owner.lookup("service:wb-ask-ai");
    this.siteSettings = owner.lookup("service:site-settings");
    this.siteSettings.wb_ask_ai_enabled = true;
    this.siteSettings.wb_ask_ai_link_enabled = true;
    this.siteSettings.wb_ask_ai_button_categories = "";
    this.topic = { id: 5, archetype: "regular", category_id: 3 };
    this.question = { id: 11, post_number: 1, user_id: 7, topic: this.topic };
  });

  hooks.afterEach(function () {
    this.service.unwatch();
  });

  test("is available when both plugins are enabled", function (assert) {
    assert.true(this.service.available);
  });

  test("is unavailable when the plugin is disabled", function (assert) {
    this.siteSettings.wb_ask_ai_enabled = false;
    assert.false(this.service.available);
  });

  test("is unavailable when the gateway plugin is disabled", function (assert) {
    this.siteSettings.wb_ask_ai_link_enabled = false;
    assert.false(this.service.available);
  });

  test("is unavailable when the gateway plugin is not installed", function (assert) {
    delete this.siteSettings.wb_ask_ai_link_enabled;
    assert.false(this.service.available);
  });

  test("follows a turn from queued to answered", function (assert) {
    this.service.receive({ event: "queued", post_id: 11, user_id: 7 });
    this.service.receive({ event: "started", post_id: 11, request_id: "r1" });
    this.service.receive({
      event: "status",
      post_id: 11,
      text: "Читаю вопрос",
    });

    let turn = this.service.turns.get(11);
    assert.strictEqual(turn.event, "status");
    assert.strictEqual(turn.text, "Читаю вопрос");
    assert.strictEqual(turn.requestId, "r1");

    this.service.receive({
      event: "answered",
      post_id: 11,
      reply_post_number: 2,
    });
    this.service.receive({ event: "finished", post_id: 11 });

    turn = this.service.turns.get(11);
    assert.strictEqual(
      turn.event,
      "answered",
      "late gateway events change nothing"
    );
    assert.strictEqual(turn.replyPostNumber, 2);
  });

  test("drops a turn the gateway rejected as already answered", function (assert) {
    this.service.receive({ event: "started", post_id: 11, request_id: "r2" });
    this.service.receive({
      event: "rejected",
      post_id: 11,
      reason: "already_answered",
    });

    assert.false(this.service.turns.has(11));
  });

  test("opens the consent panel only for the user it is meant for", function (assert) {
    this.service.receive({
      event: "consent_required",
      post_id: 11,
      user_id: 8,
    });
    assert.strictEqual(this.service.consentPostId, null);

    this.service.receive({
      event: "consent_required",
      post_id: 11,
      user_id: 7,
    });
    assert.strictEqual(this.service.consentPostId, 11);
  });

  test("takes a consent request the author missed before the topic opened", function (assert) {
    this.service.watch({ id: 5, wb_ask_ai_link_consent_post_id: 11 });
    assert.strictEqual(this.service.consentPostId, 11);

    this.service.watch({ id: 6 });
    assert.strictEqual(this.service.consentPostId, null);
  });

  test("takes the active turns of the topic it watches", function (assert) {
    this.service.watch({
      id: 5,
      wb_ask_ai_link_turns: [
        {
          post_id: 11,
          user_id: 7,
          request_id: "r3",
          started_at: "2026-11-11T10:00:00Z",
          event: { event: "status", post_id: 11, user_id: 7, text: "Ищу" },
        },
      ],
    });

    const turn = this.service.turns.get(11);
    assert.strictEqual(turn.text, "Ищу");
    assert.strictEqual(turn.since, Date.parse("2026-11-11T10:00:00Z"));

    this.service.unwatch({ id: 5 });
    assert.false(this.service.turns.has(11));
  });

  test("offers the button to the topic author on the first post only", function (assert) {
    assert.true(this.service.canAsk(this.question));

    assert.false(this.service.canAsk({ ...this.question, post_number: 2 }));
    assert.false(this.service.canAsk({ ...this.question, user_id: 8 }));
    assert.false(
      this.service.canAsk({
        ...this.question,
        topic: { ...this.topic, wb_ask_ai_link_answered: true },
      })
    );
    assert.false(
      this.service.canAsk({
        ...this.question,
        topic: { ...this.topic, closed: true },
      })
    );
  });

  test("offers the button only in the configured categories", function (assert) {
    this.siteSettings.wb_ask_ai_button_categories = "4|9";
    assert.false(this.service.canAsk(this.question));

    this.siteSettings.wb_ask_ai_button_categories = "3";
    assert.true(this.service.canAsk(this.question));
  });

  test("hides the button while the post has a turn", function (assert) {
    this.service.receive({ event: "queued", post_id: 11, user_id: 7 });

    assert.false(this.service.canAsk(this.question));
  });

  test("offers retry after a failure or a stop in the queue, not after a gateway stop", function (assert) {
    this.service.receive({
      event: "failed",
      post_id: 11,
      user_id: 7,
      reason: "quota",
    });
    assert.true(this.service.canRetry(this.question));

    this.service.receive({ event: "stopped", post_id: 11, user_id: 7 });
    assert.true(
      this.service.canRetry(this.question),
      "stopped before the gateway"
    );

    this.service.receive({ event: "started", post_id: 11, request_id: "r4" });
    this.service.receive({ event: "stopped", post_id: 11 });
    assert.false(
      this.service.canRetry(this.question),
      "the partial answer is coming"
    );
  });

  test("offers retry for a running turn only once the client gave up on it", function (assert) {
    this.service.receive({ event: "started", post_id: 11, request_id: "r6" });

    assert.false(this.service.canRetry(this.question));
    assert.true(this.service.canRetry(this.question, true));
  });

  test("starts a new turn without the stop of the previous one", function (assert) {
    this.service.receive({ event: "started", post_id: 11, request_id: "r5" });
    this.service.turns.set(11, {
      ...this.service.turns.get(11),
      stopping: true,
    });
    this.service.receive({ event: "failed", post_id: 11, reason: "error" });

    this.service.receive({ event: "queued", post_id: 11, user_id: 7 });

    assert.false(this.service.turns.get(11).stopping);
  });

  test("shows stop to the author and to the stop groups, as the server allows", function (assert) {
    assert.true(this.service.canStop({ userId: 7 }));
    assert.false(this.service.canStop({ userId: 8 }));

    this.service.currentUser.wb_ask_ai_link_stops_others = true;
    assert.true(this.service.canStop({ userId: 8 }));
  });

  test("formats the elapsed time as minutes and seconds", function (assert) {
    assert.strictEqual(formatElapsed(45_000), "00:45");
    assert.strictEqual(formatElapsed(3_725_000), "62:05");
    assert.strictEqual(formatElapsed(-5), "00:00");
  });
});
