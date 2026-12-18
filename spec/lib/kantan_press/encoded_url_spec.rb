require "rails_helper"

RSpec.describe KantanPress::EncodedUrl do
  let(:raw) { "https://techandfi.com/wp-content/uploads/2020/12/pexels-gantas-vaičiulėnas-4323761.jpg" }
  let(:encoded) { "https://techandfi.com/wp-content/uploads/2020/12/pexels-gantas-vai%C4%8Diul%C4%97nas-4323761.jpg" }

  describe ".encode" do
    it "percent-encodes non-ASCII characters as UTF-8, as a browser does" do
      expect(described_class.encode(raw)).to eq(encoded)
    end

    it "leaves an ASCII URL, and its existing escapes, exactly as they were" do
      url = "https://techandfi.com/wp-content/uploads/a%20b.jpg?w=300#top"

      expect(described_class.encode(url)).to eq(url)
    end

    it "copes with a header value that arrives as raw bytes" do
      expect(described_class.encode("/wp-content/uploads/café.jpg".b)).to eq("/wp-content/uploads/caf%C3%A9.jpg")
    end
  end

  describe ".call" do
    # URI.parse on its own refuses the raw form outright.
    it "parses a URL with raw non-ASCII characters" do
      uri = described_class.call(raw)

      expect(uri.host).to eq("techandfi.com")
      expect(uri.path).to eq("/wp-content/uploads/2020/12/pexels-gantas-vai%C4%8Diul%C4%97nas-4323761.jpg")
    end

    it "parses the raw and the encoded form to the same URI" do
      expect(described_class.call(raw)).to eq(described_class.call(encoded))
    end

    it "still refuses something that is not a URL" do
      expect { described_class.call("https://exa mple.com/") }.to raise_error(URI::InvalidURIError)
    end
  end
end
