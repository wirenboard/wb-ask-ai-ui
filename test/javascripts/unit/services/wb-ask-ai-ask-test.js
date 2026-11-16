import { getOwner } from "@ember/owner";
import { setupTest } from "ember-qunit";
import { module, test } from "qunit";
import pretender, { response } from "discourse/tests/helpers/create-pretender";

module("Unit | Service | wb-ask-ai | ask", function (hooks) {
  setupTest(hooks);

  hooks.beforeEach(function () {
    this.service = getOwner(this).lookup("service:wb-ask-ai");
    this.question = { id: 11, post_number: 1, user_id: 7 };
  });

  hooks.afterEach(function () {
    this.service.turns.clear();
    this.service.consentPostId = null;
  });

  test("shows the queued turn once the route accepts it", async function (assert) {
    pretender.post("/wb-ask-ai-link/posts/11/ask.json", () =>
      response(202, { success: "OK", already: false })
    );

    await this.service.ask(this.question);

    assert.strictEqual(this.service.turns.get(11)?.event, "queued");
  });

  test("keeps an event the channel brought before the route answered", async function (assert) {
    pretender.post("/wb-ask-ai-link/posts/11/ask.json", () => {
      this.service.receive({ event: "failed", post_id: 11, reason: "quota" });
      return response(202, { success: "OK", already: false });
    });

    await this.service.ask(this.question);

    assert.strictEqual(this.service.turns.get(11)?.event, "failed");
  });

  test("changes nothing when the post already has a turn on the server", async function (assert) {
    pretender.post("/wb-ask-ai-link/posts/11/ask.json", () =>
      response(200, { success: "OK", already: true })
    );

    await this.service.ask(this.question);

    assert.false(this.service.turns.has(11));
  });

  test("gives consent to the version of the text the link holds", async function (assert) {
    getOwner(this).lookup(
      "service:site-settings"
    ).wb_ask_ai_link_consent_version = "2026-11";
    let sentVersion;
    pretender.post("/wb-ask-ai-link/consent.json", (request) => {
      sentVersion = new URLSearchParams(request.requestBody).get("version");
      return response({ required: true, granted: true, version: "2026-11" });
    });

    await this.service.giveConsent({ ...this.question, topic: null });

    assert.strictEqual(sentVersion, "2026-11");
  });

  test("opens the consent panel on a consent refusal", async function (assert) {
    pretender.post("/wb-ask-ai-link/posts/11/ask.json", () =>
      response(403, {
        errors: ["Give your consent first."],
        extras: { consent_required: true },
      })
    );

    await this.service.ask(this.question);

    assert.strictEqual(this.service.consentPostId, 11);
    assert.false(this.service.turns.has(11));
  });
});
