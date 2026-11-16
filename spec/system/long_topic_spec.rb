# frozen_string_literal: true

RSpec.describe "Turn plaques in a topic opened past its first post" do
  fab!(:author) { Fabricate(:user, refresh_auto_groups: true) }
  fab!(:topic) { Fabricate(:topic, user: author) }
  fab!(:posts) { Fabricate.times(40, :post, topic:, user: author) }

  let(:topic_page) { PageObjects::Pages::Topic.new }

  before do
    SiteSetting.discourse_ai_enabled = true
    SiteSetting.wb_ask_ai_link_enabled = true
    enable_current_plugin
  end

  it "shows a turn of a later post while the first post is not loaded" do
    last_post = posts.last
    sign_in(author)

    topic_page.visit_topic(topic, post_number: last_post.post_number)
    expect(page).to have_css(".topic-post[data-post-number='#{last_post.post_number}']")
    expect(page).to have_no_css(".topic-post[data-post-number='1']")

    WbAskAiLink::TurnEvents.queued(last_post)
    expect(PageObjects::Components::WbAskAiPost.new(last_post)).to have_queued_turn
  end
end
