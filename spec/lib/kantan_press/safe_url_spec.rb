require "rails_helper"

RSpec.describe KantanPress::SafeUrl do
  it "returns an http or https URL as it is" do
    expect(described_class.call("https://example.com/me")).to eq("https://example.com/me")
    expect(described_class.call("http://example.com/")).to eq("http://example.com/")
  end

  it "accepts the scheme in any case" do
    expect(described_class.call("HTTPS://example.com/")).to eq("HTTPS://example.com/")
  end

  # An href with one of these runs script, or shows a page of its own, on a
  # click.
  it "refuses any other scheme" do
    expect(described_class.call("javascript:alert(1)")).to be_nil
    expect(described_class.call("JavaScript:alert(1)")).to be_nil
    expect(described_class.call("vbscript:msgbox(1)")).to be_nil
    expect(described_class.call("data:text/html,hi")).to be_nil
  end

  # A browser drops tabs, line breaks and leading spaces from a URL, so each
  # of these would still be javascript: to it.
  it "refuses a URL with whitespace hidden in the scheme" do
    expect(described_class.call("java\nscript:alert(1)")).to be_nil
    expect(described_class.call("java\tscript:alert(1)")).to be_nil
    expect(described_class.call("  javascript:alert(1)")).to be_nil
  end

  it "refuses a URL with no scheme" do
    expect(described_class.call("//example.com/x")).to be_nil
    expect(described_class.call("example.com")).to be_nil
  end

  it "refuses a URL that does not parse" do
    expect(described_class.call("http://exa mple.com/<b>")).to be_nil
  end

  it "refuses blank and non-string values" do
    expect(described_class.call(nil)).to be_nil
    expect(described_class.call("")).to be_nil
    expect(described_class.call(42)).to be_nil
  end
end
