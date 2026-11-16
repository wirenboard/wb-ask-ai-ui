import { getOwner } from "@ember/owner";
import { setupTest } from "ember-qunit";
import { module, test } from "qunit";
import WbAskAiFeedback from "discourse/plugins/wb-ask-ai-ui/discourse/components/wb-ask-ai-feedback";

module("Unit | Component | wb-ask-ai-feedback", function (hooks) {
  setupTest(hooks);

  hooks.beforeEach(function () {
    this.context = {
      currentUser: { id: 7 },
      siteSettings: getOwner(this).lookup("service:site-settings"),
    };
    Object.assign(this.context.siteSettings, {
      discourse_reactions_enabled: true,
      discourse_reactions_enabled_reactions: "+1|-1|laughing",
      discourse_reactions_reaction_for_like: "heart",
      wb_ask_ai_feedback_reactions: "+1|-1",
    });
    this.answer = {
      user_id: -101,
      topicCreatedById: 7,
      wb_ask_ai_link_gateway_reply: true,
    };
  });

  test("is shown to the asker under a gateway answer", function (assert) {
    assert.true(
      WbAskAiFeedback.shouldRender({ post: this.answer }, this.context)
    );
  });

  test("is not shown under a post the link does not mark, even with the footer", function (assert) {
    const quote = {
      user_id: 8,
      topicCreatedById: 7,
      cooked:
        '<p>Ответ</p><div class="d-wrap" data-wrap="wb-ask-ai-link-footer"><p>ИИ</p></div>',
    };
    assert.false(WbAskAiFeedback.shouldRender({ post: quote }, this.context));
  });

  test("is shown under an answer without the footer", function (assert) {
    assert.true(
      WbAskAiFeedback.shouldRender(
        { post: { ...this.answer, cooked: "<p>Ответ</p>" } },
        this.context
      )
    );
  });

  test("is not shown until discourse-reactions takes both reactions", function (assert) {
    this.context.siteSettings.discourse_reactions_enabled_reactions =
      "+1|laughing";
    assert.false(
      WbAskAiFeedback.shouldRender({ post: this.answer }, this.context)
    );

    this.context.siteSettings.wb_ask_ai_feedback_reactions = "heart|+1";
    assert.true(
      WbAskAiFeedback.shouldRender({ post: this.answer }, this.context),
      "the like reaction counts as enabled"
    );
  });

  test("is not shown to other users of the topic", function (assert) {
    this.context.currentUser = { id: 9 };
    assert.false(
      WbAskAiFeedback.shouldRender({ post: this.answer }, this.context)
    );
  });
});
