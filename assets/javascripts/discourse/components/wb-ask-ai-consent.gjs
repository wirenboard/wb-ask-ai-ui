import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import getURL from "discourse/lib/get-url";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

// The consent panel under the post, without a modal, as on the mockups.
export default class WbAskAiConsent extends Component {
  @service siteSettings;
  @service wbAskAi;

  @tracked agreed = false;
  @tracked saving = false;

  focusOnOpen = modifier((element) => element.focus());

  get post() {
    return this.args.outletArgs.post;
  }

  get open() {
    return this.wbAskAi.consentPostId === this.post.id;
  }

  get saved() {
    return this.wbAskAi.consentSavedPostId === this.post.id;
  }

  // The button and a dialog post go to the bot by themselves; another call has to be repeated.
  get savedText() {
    return this.post.post_number === 1 || this.wbAskAi.consentAsked
      ? i18n("wb_ask_ai.consent.saved")
      : i18n("wb_ask_ai.consent.saved_ask_again");
  }

  get confirmDisabled() {
    return !this.agreed || this.saving;
  }

  get termsUrl() {
    return this.siteSettings.wb_ask_ai_consent_url;
  }

  get preferencesUrl() {
    return getURL("/my/preferences/account");
  }

  @action
  toggleAgreed(event) {
    this.agreed = event.target.checked;
  }

  @action
  cancel() {
    this.agreed = false;
    this.wbAskAi.cancelConsent();
  }

  @action
  async confirm() {
    this.saving = true;
    try {
      if (await this.wbAskAi.giveConsent(this.post)) {
        this.agreed = false;
      }
    } finally {
      this.saving = false;
    }
  }

  <template>
    {{#if this.open}}
      <div class="wb-ask-ai-consent">
        <div class="wb-ask-ai-consent__title">
          {{i18n "wb_ask_ai.consent.title"}}
        </div>
        <p class="wb-ask-ai-consent__description">
          {{i18n "wb_ask_ai.consent.description"}}
          {{#if this.termsUrl}}
            <a href={{this.termsUrl}} rel="noopener noreferrer" target="_blank">
              {{i18n "wb_ask_ai.consent.terms"}}
            </a>
          {{/if}}
        </p>
        <label class="wb-ask-ai-consent__agree">
          <input
            checked={{this.agreed}}
            type="checkbox"
            {{on "change" this.toggleAgreed}}
            {{this.focusOnOpen}}
          />
          {{i18n "wb_ask_ai.consent.agree"}}
        </label>
        <div class="wb-ask-ai-consent__actions">
          <DButton
            class="btn-flat"
            @action={{this.cancel}}
            @label="wb_ask_ai.consent.cancel"
          />
          <DButton
            class="btn-primary"
            @action={{this.confirm}}
            @disabled={{this.confirmDisabled}}
            @label="wb_ask_ai.consent.continue"
          />
        </div>
      </div>
    {{else if this.saved}}
      <div class="wb-ask-ai-consent-saved">
        {{dIcon "check"}}
        {{this.savedText}}
        <a href={{this.preferencesUrl}}>
          {{i18n "wb_ask_ai.consent.revoke_in_profile"}}
        </a>
      </div>
    {{/if}}
  </template>
}
