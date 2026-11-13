import { hash } from "@ember/helper";
import { click, fillIn, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import { i18n } from "discourse-i18n";
import WbAskAiFeedback from "discourse/plugins/wb-ask-ai-ui/discourse/components/wb-ask-ai-feedback";

module("Integration | Component | wb-ask-ai-feedback", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    this.siteSettings.wb_ask_ai_feedback_reactions = "+1|-1";
    this.post = {
      id: 31,
      current_user_reaction: null,
      setProperties(values) {
        Object.assign(this, values);
      },
    };
  });

  test("asks what was wrong after «did not help» and sends the comment", async function (assert) {
    pretender.put(
      "/discourse-reactions/posts/31/custom-reactions/-1/toggle.json",
      () =>
        response({
          current_user_reaction: { id: "-1", can_undo: true },
          current_user_used_main_reaction: false,
          reaction_users_count: 1,
          reactions: [],
        })
    );
    let sentComment;
    pretender.post("/wb-ask-ai-link/posts/31/feedback.json", (request) => {
      sentComment = new URLSearchParams(request.requestBody).get("comment");
      return response(204, {});
    });
    const post = this.post;

    await render(
      <template><WbAskAiFeedback @outletArgs={{hash post=post}} /></template>
    );
    assert.dom(".wb-ask-ai-feedback__comment").doesNotExist();

    await click(".wb-ask-ai-feedback__not-helped");
    assert.dom(".wb-ask-ai-feedback__comment").exists();

    await fillIn(
      ".wb-ask-ai-feedback__comment textarea",
      "Ответ не про мой контроллер"
    );
    await click(".wb-ask-ai-feedback__comment button[type='submit']");

    assert.strictEqual(sentComment, "Ответ не про мой контроллер");
    assert.dom(".wb-ask-ai-feedback__comment").doesNotExist();
    assert
      .dom(".wb-ask-ai-feedback__thanks")
      .hasText(i18n("wb_ask_ai.feedback.comment_thanks"));
  });

  test("offers the comment again when «did not help» was chosen earlier", async function (assert) {
    this.post.current_user_reaction = { id: "-1", can_undo: true };
    const post = this.post;

    await render(
      <template><WbAskAiFeedback @outletArgs={{hash post=post}} /></template>
    );
    assert.dom(".wb-ask-ai-feedback__comment").doesNotExist();

    await click(".wb-ask-ai-feedback__comment-open");
    assert.dom(".wb-ask-ai-feedback__comment").exists();
  });
});
