import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";

export default class WbAskAiButton extends Component {
  @service wbAskAi;

  @tracked asking = false;

  @action
  async ask() {
    this.asking = true;
    try {
      await this.wbAskAi.ask(this.args.post);
    } finally {
      this.asking = false;
    }
  }

  <template>
    <DButton
      class="post-action-menu__wb-ask-ai"
      ...attributes
      @action={{this.ask}}
      @disabled={{this.asking}}
      @icon="discourse-sparkles"
      @label="wb_ask_ai.button.label"
      @title="wb_ask_ai.button.title"
    />
  </template>
}
