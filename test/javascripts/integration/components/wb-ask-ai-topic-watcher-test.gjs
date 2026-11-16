import { hash } from "@ember/helper";
import { render, settled } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import WbAskAiTopicWatcher from "discourse/plugins/wb-ask-ai-ui/discourse/components/wb-ask-ai-topic-watcher";

module("Integration | Component | wb-ask-ai-topic-watcher", function (hooks) {
  setupRenderingTest(hooks);

  hooks.afterEach(function () {
    this.owner.lookup("service:wb-ask-ai").unwatch();
  });

  test("takes the turns of a topic opened mid-turn and keeps them on new events", async function (assert) {
    const wbAskAi = this.owner.lookup("service:wb-ask-ai");
    const topic = {
      id: 5,
      wb_ask_ai_link_message_bus_last_id: 3,
      wb_ask_ai_link_turns: [
        {
          post_id: 11,
          user_id: 7,
          request_id: "r1",
          started_at: "2026-11-11T10:00:00Z",
          event: { event: "status", post_id: 11, user_id: 7, text: "Ищу" },
        },
      ],
    };

    await render(
      <template>
        <WbAskAiTopicWatcher @outletArgs={{hash model=topic}} />
      </template>
    );

    assert.strictEqual(wbAskAi.turns.get(11)?.text, "Ищу");

    wbAskAi.receive({ event: "queued", post_id: 12, user_id: 7 });
    await settled();

    assert.true(wbAskAi.turns.has(11), "an event does not reset the topic");
    assert.true(wbAskAi.turns.has(12));
  });
});
