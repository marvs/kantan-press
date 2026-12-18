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

  # Once the blog moves to a new domain, a link that still names the old one
  # costs every reader a cross-domain redirect, and search engines want links
  # between a site's own pages to point at its own addresses. The paths are
  # the same on both sites, so dropping the host is the whole fix, and it
  # keeps working if the domain ever changes again.
  describe "links to other pages on the old site" do
    it "point at the same path on this site" do
      html = %(<p>See <a href="https://techandfi.com/running-llms-in-intel-laptops/">my earlier post</a>.</p>)

      expect(rewriter.rewrite(html)).to eq(%(<p>See <a href="/running-llms-in-intel-laptops/">my earlier post</a>.</p>))
    end

    it "are found under www., plain http and a protocol-relative address" do
      html = %(<a href="http://www.techandfi.com/about/">a</a> <a href="//techandfi.com/about/">b</a>)

      expect(rewriter.rewrite(html)).to eq(%(<a href="/about/">a</a> <a href="/about/">b</a>))
    end

    it "keep their query and fragment, and a bare domain becomes the home page" do
      html = %(<a href="https://techandfi.com/?p=950#comments">a</a> <a href="https://techandfi.com">b</a>)

      expect(rewriter.rewrite(html)).to eq(%(<a href="/?p=950#comments">a</a> <a href="/">b</a>))
    end

    it "are rewritten inside single quotes too, as classic posts sometimes have them" do
      html = %(<a href='https://techandfi.com/about/'>About</a>)

      expect(rewriter.rewrite(html)).to eq(%(<a href='/about/'>About</a>))
    end

    # An old date-based permalink would otherwise cost a second redirect on
    # the new site, through the table the importer filled.
    it "go straight to where a recorded redirect sends them" do
      Redirect.create!(from_path: "/2016/12/2016-year-in-review", to_path: "/2016-year-in-review/")
      html = %(<a href="https://techandfi.com/2016/12/2016-year-in-review/#goals">2016</a>)

      expect(rewriter.rewrite(html)).to eq(%(<a href="/2016-year-in-review/#goals">2016</a>))
    end

    it "are rewritten even with no media host configured" do
      rewriter = described_class.new(legacy_site_url: "https://techandfi.com", media_base_url: nil)

      expect(rewriter.rewrite(%(<a href="https://techandfi.com/about/">About</a>))).to eq(%(<a href="/about/">About</a>))
    end

    # The visible text of a link is the author's prose; only the address
    # changes.
    it "leave an address written out in the text alone" do
      html = %(<p>My old blog was https://techandfi.com/about/ for years.</p>)

      expect(rewriter.rewrite(html)).to eq(html)
    end

    it "leave other sites, mail links and paths that are already local alone" do
      html = %(<a href="https://elsewhere.example/about/">a</a> <a href="mailto:me@techandfi.com">b</a> ) +
             %(<a href="/about/">c</a> <a href="https://techandfi.com.evil.example/x">d</a>)

      expect(rewriter.rewrite(html)).to eq(html)
    end

    # An uploads URL is the image pass's job: it belongs on the media host,
    # and as a local path it would be a 404.
    it "leave a link to an uploaded file to the media host" do
      html = %(<a href="https://techandfi.com/wp-content/uploads/2016/12/chart.jpg">Full size</a>)

      expect(rewriter.rewrite(html)).to eq(%(<a href="https://cdn.example.test/wp-content/uploads/2016/12/chart.jpg">Full size</a>))
      expect(rewriter.rewrite_links(html)).to eq(html)
    end
  end
end
