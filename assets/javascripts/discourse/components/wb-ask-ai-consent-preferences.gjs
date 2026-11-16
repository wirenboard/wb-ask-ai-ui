import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

// Consent state and revocation on the user's own account preferences.
export default class WbAskAiConsentPreferences extends Component {
  static shouldRender(args, context) {
    return (
      !!context.currentUser &&
      args.model?.id === context.currentUser.id &&
      context.siteSettings.wb_ask_ai_enabled === true &&
      context.siteSettings.wb_ask_ai_link_enabled === true
    );
  }

  @tracked consent = null;
  @tracked saving = false;

  constructor() {
    super(...arguments);
    this.#load();
  }

  @action
  async revoke() {
    this.saving = true;
    try {
      this.consent = await ajax("/wb-ask-ai-link/consent.json", {
        type: "DELETE",
      });
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  async #load() {
    try {
      this.consent = await ajax("/wb-ask-ai-link/consent.json");
    } catch (error) {
      popupAjaxError(error);
    }
  }

  <template>
    {{#if this.consent.required}}
      <div class="control-group wb-ask-ai-preferences">
        <label class="control-label">{{i18n
            "wb_ask_ai.preferences.title"
          }}</label>
        <div class="instructions">
          {{i18n "wb_ask_ai.preferences.description"}}
        </div>
        {{#if this.consent.granted}}
          <p>
            {{i18n
              "wb_ask_ai.preferences.granted"
              version=this.consent.version
            }}
          </p>
          <DButton
            class="btn-default"
            @action={{this.revoke}}
            @disabled={{this.saving}}
            @label="wb_ask_ai.preferences.revoke"
          />
        {{else}}
          <p>{{i18n "wb_ask_ai.preferences.not_granted"}}</p>
        {{/if}}
      </div>
    {{/if}}
  </template>
}
