require "rails_helper"

RSpec.describe Comments::TurnstileVerifier do
  let(:verify_url) { "https://challenges.cloudflare.com/turnstile/v0/siteverify" }

  before do
    allow(KantanPress::Config).to receive(:turnstile_secret_key).and_return("test-secret")
  end

  def stub_siteverify(body, status: 200)
    stub_request(:post, verify_url)
      .with(body: { "secret" => "test-secret", "response" => "reader-token" })
      .to_return(status: status, body: body.is_a?(String) ? body : body.to_json,
                 headers: { "Content-Type" => "application/json" })
  end

  it "accepts a token Cloudflare says is good" do
    stub_siteverify({ "success" => true, "error-codes" => [] })

    expect(described_class.call("reader-token")).to be(true)
  end

  it "refuses a token Cloudflare rejects" do
    stub_siteverify({ "success" => false, "error-codes" => [ "invalid-input-response" ] })

    expect(described_class.call("reader-token")).to be(false)
  end

  # The secret is what proves the request comes from this site, and the
  # widget's token alone proves nothing.
  it "sends the secret key along with the token" do
    request = stub_siteverify({ "success" => true })

    described_class.call("reader-token")

    expect(request).to have_been_requested.once
  end

  describe "without asking Cloudflare" do
    it "refuses a blank token" do
      expect(described_class.call("")).to be(false)
      expect(described_class.call(nil)).to be(false)
      expect(a_request(:post, verify_url)).not_to have_been_made
    end

    # A hand-made POST can send the field as an array or a hash.
    it "refuses a token that is not a string" do
      expect(described_class.call([ "reader-token" ])).to be(false)
      expect(described_class.call({ "a" => "b" })).to be(false)
      expect(a_request(:post, verify_url)).not_to have_been_made
    end

    it "refuses a token longer than Cloudflare's 2048-character limit" do
      expect(described_class.call("a" * 2049)).to be(false)
      expect(a_request(:post, verify_url)).not_to have_been_made
    end

    it "refuses every token when no secret key is configured" do
      allow(KantanPress::Config).to receive(:turnstile_secret_key).and_return(nil)

      expect(described_class.call("reader-token")).to be(false)
      expect(a_request(:post, verify_url)).not_to have_been_made
    end
  end

  # Fails closed: a comment that could not be checked is not saved.
  describe "when Cloudflare cannot be asked" do
    it "refuses on a timeout" do
      stub_request(:post, verify_url).to_timeout

      expect(described_class.call("reader-token")).to be(false)
    end

    it "refuses when the connection fails" do
      stub_request(:post, verify_url).to_raise(Errno::ECONNREFUSED)

      expect(described_class.call("reader-token")).to be(false)
    end

    it "refuses on an error status" do
      stub_siteverify({ "success" => true }, status: 500)

      expect(described_class.call("reader-token")).to be(false)
    end

    it "refuses a reply that is not JSON" do
      stub_siteverify("<html>Bad gateway</html>")

      expect(described_class.call("reader-token")).to be(false)
    end

    it "refuses JSON that is not an object" do
      stub_siteverify("true")

      expect(described_class.call("reader-token")).to be(false)
    end

    it "logs why" do
      stub_request(:post, verify_url).to_raise(Errno::ECONNREFUSED)
      allow(Rails.logger).to receive(:warn)

      described_class.call("reader-token")

      expect(Rails.logger).to have_received(:warn).with(/Turnstile/)
    end
  end
end
