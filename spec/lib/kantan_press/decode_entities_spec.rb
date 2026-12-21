require "rails_helper"

RSpec.describe KantanPress::DecodeEntities do
  it "decodes numeric and named entities" do
    expect(described_class.call("Tom &amp; Jerry&#039;s [&#8230;] &hellip;&nbsp;x")).to eq("Tom & Jerry's […] …\u00A0x")
  end

  # The result is escaped on output, so markup shows as text there.
  it "keeps tags as text" do
    expect(described_class.call("<b>bold</b> &lt;i&gt;")).to eq("<b>bold</b> <i>")
  end

  it "leaves a bare ampersand alone" do
    expect(described_class.call("R&D & more")).to eq("R&D & more")
  end

  it "returns an empty string for nil" do
    expect(described_class.call(nil)).to eq("")
  end
end
