# frozen_string_literal: true

# The whole chain through the gateway stub that ships with the connection plugin.
RSpec.describe "Ask AI and stop" do
  fab!(:gateway_model) { Fabricate(:vllm_model, api_key: "stub-key") }
  fab!(:agent) do
    Fabricate(
      :ai_agent,
      default_llm: gateway_model,
      allowed_group_ids: [Group::AUTO_GROUPS[:trust_level_0]],
    ).tap(&:ensure_user!)
  end
  fab!(:author) { Fabricate(:user, refresh_auto_groups: true) }
  fab!(:topic) { Fabricate(:topic, user: author) }
  fab!(:question) { Fabricate(:post, topic:, user: author) }

  let(:topic_page) { PageObjects::Pages::Topic.new }
  let(:ask_ai) { PageObjects::Components::WbAskAiPost.new(question) }
  let(:stub_dir) { Dir.mktmpdir("gateway-stub") }
  let(:stub_port) do
    server = TCPServer.new("127.0.0.1", 0)
    server.addr[1].tap { server.close }
  end
  let(:gateway_url) { "http://127.0.0.1:#{stub_port}" }

  before do
    gateway_model.update!(url: "#{gateway_url}/v1/chat/completions")
    SiteSetting.discourse_ai_enabled = true
    SiteSetting.ai_bot_enabled = true
    SiteSetting.ai_bot_allowed_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    SiteSetting.wb_ask_ai_link_enabled = true
    SiteSetting.wb_ask_ai_link_agent_id = agent.id
    SiteSetting.wb_ask_ai_link_gateway_url = gateway_url
    enable_current_plugin
    start_gateway_stub
  end

  # Not `after`: rspec-rails replaces extra_failure_lines in its own after hook, which runs later.
  append_after do |example|
    stop_gateway_stub(example)
    stop_reply_worker
  end

  # A long step holds the first status until the stop, so the test does not race the stub.
  def start_gateway_stub
    events_key =
      Fabricate(
        :api_key,
        user: Discourse.system_user,
        api_key_scopes: [ApiKeyScope.new(resource: "wb_ask_ai_link", action: "post_event")],
      )
    key_file = File.join(stub_dir, "api-key")
    File.write(key_file, events_key.key)
    @stub_log = File.join(stub_dir, "stub.log")
    @stub_pid =
      Process.spawn(
        "python3",
        "-I",
        File.join(
          Discourse.plugins_by_name["wb-ask-ai-link"].directory,
          "script",
          "gateway_stub.py",
        ),
        "--host",
        "127.0.0.1",
        "--port",
        stub_port.to_s,
        "--discourse",
        Discourse.base_url,
        "--api-key-file",
        key_file,
        "--model-key",
        gateway_model.api_key,
        "--delay",
        "60",
        "--keepalive",
        "1",
        %i[out err] => @stub_log,
      )
    wait_for_stub
  end

  def wait_for_stub
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
    begin
      TCPSocket.new("127.0.0.1", stub_port).close
    rescue Errno::ECONNREFUSED
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        raise "the gateway stub did not start:\n#{File.read(@stub_log)}"
      end
      sleep 0.1
      retry
    end
  end

  # On a failure the stub log goes into the report: CI keeps only screenshots.
  def stop_gateway_stub(example)
    if @stub_pid
      Process.kill("TERM", @stub_pid)
      Process.wait(@stub_pid)
    end
    if example.exception && @stub_log && File.exist?(@stub_log)
      lines = (example.metadata[:extra_failure_lines] ||= +"")
      lines << "\nGateway stub log:\n#{File.read(@stub_log)}"
    end
  ensure
    FileUtils.rm_rf(stub_dir)
  end

  # Rethrows the job's error; a hung job is killed before the next example uses the connection.
  def stop_reply_worker
    return if !@reply_worker

    @reply_worker.kill.join(5) if @reply_worker.join(10).nil?
  end

  # Specs have no Sidekiq: the queued reply runs in a thread, as a worker would run it.
  def run_queued_reply
    job = nil
    try_until_success { expect(job = Jobs::WbAskAiLinkReply.jobs.last).to be_present }
    @reply_worker = Thread.new { Jobs::WbAskAiLinkReply.new.perform_immediately(job["args"].first) }
  end

  it "lets the author ask AI, follow the turn, stop it and read the partial answer" do
    sign_in(author)
    topic_page.visit_topic(topic)

    ask_ai.click_ask
    expect(ask_ai).to have_queued_turn

    run_queued_reply
    expect(ask_ai).to have_turn_status("Читаю вопрос и историю темы")

    ask_ai.click_stop
    expect(topic_page).to have_post_content(post_number: 2, content: "Ход остановлен по запросу")
    expect(ask_ai).to have_answered_turn(reply_post_number: 2)
  end
end
