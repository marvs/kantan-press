require "rails_helper"

RSpec.describe Wordpress::ContentRewriter do
  let(:rewriter) { described_class.new(legacy_site_url: "https://techandfi.com", media_base_url: "https://cdn.example.test") }

  # WordPress keeps accented letters in upload filenames and writes the URL
  # into post content as-is, so a real export has raw UTF-8 in image URLs.
  describe "an upload whose filename has non-ASCII characters" do
    let(:path) { "/wp-content/uploads/2020/12/pexels-gantas-vaičiulėnas-4323761-683x1024.jpg" }
    let(:block) do
      %(<!-- wp:image {"id":1506} -->\n<figure class="wp-block-image"><img src="https://techandfi.com#{path}" alt="" class="wp-image-1506"/>) +
        %(<figcaption>Is this you?</figcaption></figure>\n<!-- /wp:image -->)
    end

    it "is found, so the image gets downloaded" do
      expect(rewriter.upload_urls(block)).to eq([ "https://techandfi.com#{path}" ])
    end

    # Byte-identical apart from the host, like every other image: the block
    # markup is stored verbatim, and a browser encodes the path itself.
    it "is moved onto the media host with its path exactly as written" do
      expect(rewriter.rewrite(block)).to eq(block.sub("https://techandfi.com", "https://cdn.example.test"))
    end

    it "is rewritten in every srcset candidate" do
      srcset = %(srcset="https://techandfi.com/wp-content/uploads/2020/12/vaičiulėnas-300x450.jpg 300w, ) +
               %(https://techandfi.com/wp-content/uploads/2020/12/vaičiulėnas.jpg 896w")

      expect(rewriter.rewrite(srcset)).to eq(srcset.gsub("https://techandfi.com", "https://cdn.example.test"))
    end

    it "is left alone on a host that is not the old site" do
      html = %(<img src="https://elsewhere.example/wp-content/uploads/2020/12/vaičiulėnas.jpg">)

      expect(rewriter.upload_urls(html)).to be_empty
      expect(rewriter.rewrite(html)).to eq(html)
    end
  end

  it "keeps a percent-encoded path's escapes as they were" do
    html = %(<img src="https://techandfi.com/wp-content/uploads/2026/05/caf%C3%A9%20au%20lait.jpg">)

    expect(rewriter.rewrite(html))
      .to eq(%(<img src="https://cdn.example.test/wp-content/uploads/2026/05/caf%C3%A9%20au%20lait.jpg">))
  end

  it "treats www. and the bare domain as the same old site" do
    html = %(<img src="https://www.techandfi.com/wp-content/uploads/2026/05/a.jpg">)

    expect(rewriter.rewrite(html)).to eq(%(<img src="https://cdn.example.test/wp-content/uploads/2026/05/a.jpg">))
  end
end
