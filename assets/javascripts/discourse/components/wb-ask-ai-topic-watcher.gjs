import Component from "@glimmer/component";
import { schedule } from "@ember/runloop";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";

// Subscribes to the turn events of the topic on screen; switches with the topic.
export default class WbAskAiTopicWatcher extends Component {
  @service wbAskAi;

  // Deferred: watch reads and writes tracked turns, which a render must not do.
  watch = modifier((element, [topic]) => {
    schedule("afterRender", () => this.wbAskAi.watch(topic));
    return () => this.wbAskAi.unwatch(topic);
  });

  <template>
    <span hidden {{this.watch @outletArgs.model}}></span>
  </template>
}
