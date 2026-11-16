import { hash } from "@ember/helper";
import { render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import { i18n } from "discourse-i18n";
import WbAskAiTurn from "discourse/plugins/wb-ask-ai-ui/discourse/components/wb-ask-ai-turn";

module("Integration | Component | wb-ask-ai-turn", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    this.wbAskAi = this.owner.lookup("service:wb-ask-ai");
    this.post = { id: 21, post_number: 1, topic: { url: "/t/topic/5" } };
  });

  hooks.afterEach(function () {
    this.wbAskAi.turns.clear();
  });

  function turn(attributes) {
    const now = Date.now();
    return { postId: 21, since: now - 45_000, updatedAt: now, ...attributes };
  }

  test("shows a running turn with its step, timer and stop to its author", async function (assert) {
    this.wbAskAi.turns.set(
      21,
      turn({
        event: "status",
        text: "Ищу в документации",
        userId: this.currentUser.id,
      })
    );
    const post = this.post;

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn.--working").exists();
    assert
      .dom(".wb-ask-ai-turn__title")
      .hasText(i18n("wb_ask_ai.turn.working"));
    assert.dom(".wb-ask-ai-turn__detail").hasText("Ищу в документации");
    assert
      .dom(".wb-ask-ai-turn__elapsed")
      .hasText(i18n("wb_ask_ai.turn.elapsed", { time: "00:45" }));
    assert.dom(".wb-ask-ai-turn__stop").exists();
  });

  test("hides stop from other users", async function (assert) {
    this.wbAskAi.turns.set(21, turn({ event: "started", userId: -100 }));
    const post = this.post;

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn.--working").exists();
    assert.dom(".wb-ask-ai-turn__stop").doesNotExist();
  });

  test("links to the answer once it is posted", async function (assert) {
    this.wbAskAi.turns.set(21, turn({ event: "answered", replyPostNumber: 2 }));
    const post = this.post;

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn.--answered").exists();
    assert.dom(".wb-ask-ai-turn__go").hasAttribute("href", "/t/topic/5/2");
  });

  test("shows the failure reason on an orange plaque", async function (assert) {
    this.wbAskAi.turns.set(21, turn({ event: "failed", reason: "quota" }));
    const post = this.post;

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn.--failed").exists();
    assert
      .dom(".wb-ask-ai-turn__title")
      .hasText(i18n("wb_ask_ai.turn.reasons.quota"));
  });

  test("gives up on a turn that went silent", async function (assert) {
    const silentSince = Date.now() - this.wbAskAi.turnTimeoutMs - 1000;
    this.wbAskAi.turns.set(
      21,
      turn({ event: "status", since: silentSince, updatedAt: silentSince })
    );
    const post = this.post;

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn.--failed").exists();
    assert
      .dom(".wb-ask-ai-turn__title")
      .hasText(i18n("wb_ask_ai.turn.reasons.timeout"));
  });

  test("offers the author to ask again once the turn went silent", async function (assert) {
    const silentSince = Date.now() - this.wbAskAi.turnTimeoutMs - 1000;
    this.wbAskAi.turns.set(
      21,
      turn({ event: "status", since: silentSince, updatedAt: silentSince })
    );
    const post = { ...this.post, user_id: this.currentUser.id };

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn__retry").exists();
  });

  test("offers no retry under an answer, however old", async function (assert) {
    const longAgo = Date.now() - this.wbAskAi.turnTimeoutMs - 1000;
    this.wbAskAi.turns.set(
      21,
      turn({
        event: "answered",
        replyPostNumber: 2,
        since: longAgo,
        updatedAt: longAgo,
      })
    );
    const post = { ...this.post, user_id: this.currentUser.id };

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn.--answered").exists();
    assert.dom(".wb-ask-ai-turn__retry").doesNotExist();
  });

  test("renders nothing for a post without a turn", async function (assert) {
    const post = this.post;

    await render(
      <template><WbAskAiTurn @outletArgs={{hash post=post}} /></template>
    );

    assert.dom(".wb-ask-ai-turn").doesNotExist();
  });
});
