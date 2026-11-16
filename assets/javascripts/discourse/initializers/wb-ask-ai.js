import { withPluginApi } from "discourse/lib/plugin-api";
import WbAskAiButton from "../components/wb-ask-ai-button.gjs";
import WbAskAiConsent from "../components/wb-ask-ai-consent.gjs";
import WbAskAiConsentPreferences from "../components/wb-ask-ai-consent-preferences.gjs";
import WbAskAiFeedback from "../components/wb-ask-ai-feedback.gjs";
import WbAskAiTopicWatcher from "../components/wb-ask-ai-topic-watcher.gjs";
import WbAskAiTurn from "../components/wb-ask-ai-turn.gjs";

export default {
  name: "wb-ask-ai",

  initialize(container) {
    const wbAskAi = container.lookup("service:wb-ask-ai");
    if (!wbAskAi.available) {
      return;
    }

    withPluginApi((api) => {
      api.addTrackedTopicProperties("wb_ask_ai_link_answered");
      // Not topic-above-post-stream: core drops it while the first post is not loaded.
      api.renderInOutlet("topic-above-posts", WbAskAiTopicWatcher);
      api.renderAfterWrapperOutlet("post-content-cooked-html", WbAskAiTurn);
      api.renderAfterWrapperOutlet("post-content-cooked-html", WbAskAiConsent);
      api.renderAfterWrapperOutlet("post-content-cooked-html", WbAskAiFeedback);
      api.renderInOutlet("user-preferences-account", WbAskAiConsentPreferences);

      api.registerValueTransformer(
        "post-menu-buttons",
        ({ value: dag, context: { post, buttonKeys } }) => {
          if (wbAskAi.canAsk(post)) {
            // Right after "Reply", as on the mockups.
            dag.add("wb-ask-ai", WbAskAiButton, { after: buttonKeys.REPLY });
          }
        }
      );
    });
  },
};
