require "rails_helper"

# Search engines read the sitemap to find every page without crawling for it.
# After a domain move it is how the new addresses get discovered quickly, so
# Search Console asks for one.
RSpec.describe "GET /sitemap.xml" do
  def locations = Nokogiri::XML(response.body).remove_namespaces!.xpath("//url/loc").map(&:text)

  it "lists the home page and every published post and page, as XML" do
    create(:post, slug: "index-funds")
    create(:post, :page, slug: "about")

    get "/sitemap.xml"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/xml")
    expect(Nokogiri::XML(response.body).root.namespace.href).to eq("http://www.sitemaps.org/schemas/sitemap/0.9")
    expect(locations).to contain_exactly("http://www.example.com/", "http://www.example.com/index-funds/",
                                         "http://www.example.com/about/")
  end

  it "leaves out drafts and posts scheduled for later" do
    create(:post, :draft, slug: "not-ready")
    create(:post, :scheduled, slug: "next-week")

    get "/sitemap.xml"

    expect(locations).to eq([ "http://www.example.com/" ])
  end

  # The addresses come from the request, so the sitemap names whichever
  # domain the site is served on — the new one after a move.
  it "names the host the site is served on" do
    create(:post, slug: "index-funds")

    get "/sitemap.xml", headers: { "Host" => "thestoicengineer.com" }

    expect(locations).to include("http://thestoicengineer.com/index-funds/")
  end

  it "gives each post the time it last changed" do
    post = create(:post, slug: "index-funds")
    post.update_columns(updated_at: Time.utc(2026, 11, 2, 9, 30))

    get "/sitemap.xml"

    entry = Nokogiri::XML(response.body).remove_namespaces!.at_xpath("//url[loc='http://www.example.com/index-funds/']")
    expect(entry.at_xpath("lastmod").text).to eq("2026-11-02T09:30:00Z")
  end

  # The route matches the literal file name, so the extensionless path is
  # still free for a post.
  it "does not take the slug \"sitemap\" from a post" do
    create(:post, slug: "sitemap", title: "How I map my site")

    get "/sitemap/"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("How I map my site")
  end
end
