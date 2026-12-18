require "rails_helper"

RSpec.describe Seo::ArticleStructuredData do
  let(:url) { "https://thestoicengineer.com/index-funds/" }
  let(:author) { create(:user, email_address: "marvin@example.com", display_name: "Marvin Baltazar") }
  let(:post) do
    create(:post, title: "Index Funds", author: author, published_at: Time.utc(2026, 7, 30, 14, 47))
  end

  def script(record = post) = described_class.call(record, url: url)
  def data(record = post) = JSON.parse(Nokogiri::HTML.fragment(script(record)).at_css("script").text)

  it "returns a JSON-LD script element" do
    element = Nokogiri::HTML.fragment(script).at_css("script")

    expect(element["type"]).to eq("application/ld+json")
    expect(script).to be_html_safe
  end

  it "describes the post as a schema.org BlogPosting" do
    expect(data).to eq(
      "@context" => "https://schema.org",
      "@type" => "BlogPosting",
      "headline" => "Index Funds",
      "datePublished" => "2026-07-30T14:47:00Z",
      "author" => { "@type" => "Person", "name" => "Marvin Baltazar" },
      "mainEntityOfPage" => url
    )
  end

  # Imported posts all carry the same updated_at, from a bulk rewrite. Stated
  # as dateModified, it would tell Google that every old post changed that day.
  it "leaves out dateModified" do
    expect(data).not_to have_key("dateModified")
  end

  # The email is the sign-in name. The byline falls back to its local part, so
  # check the whole address never appears.
  it "names the author by their byline, never by their email address" do
    author.update!(display_name: nil)

    expect(data["author"]["name"]).to eq("marvin")
    expect(script).not_to include("marvin@example.com")
  end

  it "leaves out the author when the post has none" do
    post.update!(author: nil)

    expect(data).not_to have_key("author")
  end

  it "gives the featured image once it is stored" do
    post.update!(featured_media_item: create(:media_item, :stored, key: "wp-content/uploads/2026/07/cover.jpg"))

    expect(data["image"]).to eq("/media/wp-content/uploads/2026/07/cover.jpg")
  end

  it "gives no image while the featured image is not stored" do
    post.update!(featured_media_item: create(:media_item, key: "wp-content/uploads/2026/07/cover.jpg"))

    expect(data).not_to have_key("image")
  end

  # A page such as /about/ is not a blog post.
  it "returns nothing for a page" do
    expect(script(create(:post, :page))).to be_nil
  end

  # The title is the author's own, but it lands inside a <script> element. A
  # literal </script> in it would end the element early and let the rest of the
  # title run as markup.
  it "keeps a title that contains </script> inside the element" do
    post.update!(title: %(Escaping </script><script>alert("x")</script> in Rails))

    expect(script.scan("</script>").size).to eq(1)
    expect(data["headline"]).to eq(%(Escaping </script><script>alert("x")</script> in Rails))
  end
end
