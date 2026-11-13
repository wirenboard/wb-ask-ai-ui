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
    this.context.siteSettings.discourse_reactions_enabled = true;
    this.answer = {
      user_id: -101,
      topicCreatedById: 7,
      cooked:
        '<p>Ответ</p><div class="d-wrap" data-wrap="wb-ask-ai-link-footer"><p>ИИ</p></div>',
    };
  });

  test("is shown to the asker under a gateway answer", function (assert) {
    assert.true(
      WbAskAiFeedback.shouldRender({ post: this.answer }, this.context)
    );
  });

  test("is not shown under a human post that quotes the footer", function (assert) {
    const quote = { ...this.answer, user_id: 8 };
    assert.false(WbAskAiFeedback.shouldRender({ post: quote }, this.context));
  });

  test("is not shown to other users of the topic", function (assert) {
    this.context.currentUser = { id: 9 };
    assert.false(
      WbAskAiFeedback.shouldRender({ post: this.answer }, this.context)
    );
  });
});
