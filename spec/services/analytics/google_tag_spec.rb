require "rails_helper"

RSpec.describe Analytics::GoogleTag do
  it "renders nothing when no measurement ID is set" do
    allow(KantanPress::Config).to receive(:google_analytics_id).and_return(nil)

    expect(described_class.call).to be_nil
  end

  it "loads gtag.js and configures it with the measurement ID" do
    allow(KantanPress::Config).to receive(:google_analytics_id).and_return("G-ABC1234567")

    html = described_class.call

    expect(html).to include('<script async src="https://www.googletagmanager.com/gtag/js?id=G-ABC1234567"></script>',
                            "gtag('config', 'G-ABC1234567');")
    expect(html).to be_html_safe
  end
end
