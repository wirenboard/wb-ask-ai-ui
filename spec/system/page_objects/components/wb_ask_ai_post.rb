# frozen_string_literal: true

module PageObjects
  module Components
    # Ask AI on one topic post: the button in its menu and the turn plaque under it.
    class WbAskAiPost < PageObjects::Components::Base
      def initialize(post)
        @post_selector = ".topic-post[data-post-number='#{post.post_number}']"
      end

      def click_ask
        find("#{@post_selector} .post-action-menu__wb-ask-ai").click
      end

      def click_stop
        find("#{@post_selector} .wb-ask-ai-turn__stop").click
      end

      def has_queued_turn?
        has_css?(
          "#{@post_selector} .wb-ask-ai-turn.--working",
          text: I18n.t("js.wb_ask_ai.turn.queued"),
        )
      end

      def has_turn_status?(text)
        has_css?("#{@post_selector} .wb-ask-ai-turn.--working .wb-ask-ai-turn__detail", text:)
      end

      def has_answered_turn?(reply_post_number:)
        has_css?(
          "#{@post_selector} .wb-ask-ai-turn.--answered a.wb-ask-ai-turn__go[href$='/#{reply_post_number}']",
          text: I18n.t("js.wb_ask_ai.turn.go_to_answer"),
        )
      end
    end
  end
end
