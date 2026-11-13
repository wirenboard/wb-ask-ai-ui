import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { action } from "@ember/object";
import { service } from "@ember/service";
import Form from "discourse/components/form";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import { i18n } from "discourse-i18n";

// The gateway marks its answers with this block; see the contract, section 6.
const FOOTER_MARK = 'data-wrap="wb-ask-ai-link-footer"';
const REACTION_FIELDS = [
  "current_user_reaction",
  "current_user_used_main_reaction",
  "reaction_users_count",
  "reactions",
];

// "Did it help?" for the asker under a gateway answer, on discourse-reactions reactions.
export default class WbAskAiFeedback extends Component {
  // A bot post only: anyone can quote the footer or type the wrap block by hand.
  static shouldRender(args, context) {
    const post = args.post;
    return (
      !!context.currentUser &&
      context.siteSettings.discourse_reactions_enabled === true &&
      post?.user_id < 0 &&
      post.topicCreatedById === context.currentUser.id &&
      !!post.cooked?.includes(FOOTER_MARK)
    );
  }

  @service siteSettings;

  @tracked saving = false;
  @tracked commentOpen = false;
  @tracked commentSent = false;

  commentData = { comment: "" };

  get post() {
    return this.args.outletArgs.post;
  }

  get chosen() {
    return this.post.current_user_reaction?.id;
  }

  get helpedChosen() {
    return !!this.chosen && this.chosen === this.reactions.helped;
  }

  get notHelpedChosen() {
    return !!this.chosen && this.chosen === this.reactions.notHelped;
  }

  // The reaction can also be removed from the regular reactions menu.
  get showCommentForm() {
    return this.commentOpen && this.notHelpedChosen;
  }

  // discourse-reactions lets a reaction be changed only within the undo window.
  get locked() {
    return this.post.current_user_reaction?.can_undo === false;
  }

  get reactions() {
    const [helped, notHelped] = (
      this.siteSettings.wb_ask_ai_feedback_reactions || ""
    )
      .split("|")
      .filter(Boolean);
    return { helped, notHelped };
  }

  @action
  async vote(reaction) {
    this.saving = true;
    try {
      const result = await ajax(
        `/discourse-reactions/posts/${this.post.id}/custom-reactions/${encodeURIComponent(reaction)}/toggle.json`,
        { type: "PUT" }
      );
      this.post.setProperties(
        Object.fromEntries(
          REACTION_FIELDS.map((field) => [field, result[field]])
        )
      );
      this.commentOpen = this.notHelpedChosen;
      this.commentSent = false;
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  @action
  openComment() {
    this.commentOpen = true;
  }

  @action
  closeComment() {
    this.commentOpen = false;
  }

  @action
  async sendComment(data) {
    try {
      await ajax(`/wb-ask-ai-link/posts/${this.post.id}/feedback.json`, {
        type: "POST",
        data: { comment: data.comment },
      });
      this.commentOpen = false;
      this.commentSent = true;
    } catch (error) {
      popupAjaxError(error);
    }
  }

  <template>
    {{#if this.reactions.notHelped}}
      <div class="wb-ask-ai-feedback">
        <span class="wb-ask-ai-feedback__question">
          {{i18n "wb_ask_ai.feedback.question"}}
        </span>
        <DButton
          aria-pressed={{if this.helpedChosen "true" "false"}}
          class={{dConcatClass
            "btn-default wb-ask-ai-feedback__helped"
            (if this.helpedChosen "--chosen")
          }}
          @action={{fn this.vote this.reactions.helped}}
          @disabled={{if this.saving true this.locked}}
          @icon="thumbs-up"
          @label="wb_ask_ai.feedback.helped"
        />
        <DButton
          aria-pressed={{if this.notHelpedChosen "true" "false"}}
          class={{dConcatClass
            "btn-default wb-ask-ai-feedback__not-helped"
            (if this.notHelpedChosen "--chosen")
          }}
          @action={{fn this.vote this.reactions.notHelped}}
          @disabled={{if this.saving true this.locked}}
          @icon="thumbs-down"
          @label="wb_ask_ai.feedback.not_helped"
        />
        {{#if this.commentSent}}
          <div class="wb-ask-ai-feedback__thanks" role="status">
            {{i18n "wb_ask_ai.feedback.comment_thanks"}}
          </div>
        {{else if this.showCommentForm}}
          {{! The length limit matches Feedback::MAX_LENGTH of the gateway plugin. }}
          <Form
            class="wb-ask-ai-feedback__comment"
            @data={{this.commentData}}
            @onSubmit={{this.sendComment}}
            as |form|
          >
            <form.Field
              @description={{i18n "wb_ask_ai.feedback.comment_description"}}
              @format="full"
              @name="comment"
              @title={{i18n "wb_ask_ai.feedback.comment_title"}}
              @type="textarea"
              @validation="required|length:1,1000"
              as |field|
            >
              <field.Control />
            </form.Field>
            <form.Actions>
              <form.Submit @label="wb_ask_ai.feedback.comment_send" />
              <form.Button
                class="btn-flat"
                @action={{this.closeComment}}
                @label="wb_ask_ai.feedback.comment_cancel"
              />
            </form.Actions>
          </Form>
        {{else if this.notHelpedChosen}}
          <DButton
            class="btn-flat btn-small wb-ask-ai-feedback__comment-open"
            @action={{this.openComment}}
            @label="wb_ask_ai.feedback.comment_open"
          />
        {{/if}}
      </div>
    {{/if}}
  </template>
}
