require "rails_helper"

# Each post, page and archive answers at one path: the WordPress form, with the
# trailing slash. The other form is a 301 to it, so a search engine sees one
# URL per page instead of two that it must reconcile through rel=canonical.
RSpec.describe "canonical paths" do
  describe "a post" do
    before { create(:post, slug: "hello", title: "Hello there") }

    it "answers at the path with the trailing slash" do
      get "/hello/"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Hello there")
    end

    it "redirects the slash-less path permanently" do
      get "/hello"

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to("/hello/")
    end

    # Campaign tags arrive as a query string. Dropping them would hide where a
    # visit came from.
    it "keeps the query string through the redirect" do
      get "/hello?utm_source=newsletter&utm_medium=email"

      expect(response).to redirect_to("/hello/?utm_source=newsletter&utm_medium=email")
    end

    # The target comes from the record, never from the request. A path that
    # starts with "//" would otherwise become a protocol-relative URL, and the
    # redirect would leave the site.
    it "never builds the target from the request path" do
      get "/hello", env: { "PATH_INFO" => "//hello" }

      expect(response).to have_http_status(:moved_permanently)
      expect(response.location).to eq("http://www.example.com/hello/")
    end
  end

  it "treats a page the same as a post" do
    create(:post, :page, slug: "about")

    get "/about"

    expect(response).to redirect_to("/about/")
  end

  it "does not redirect a draft, so it stays a 404" do
    create(:post, :draft, slug: "not-ready")

    get "/not-ready"

    expect(response).to have_http_status(:not_found)
  end

  it "does not redirect an unknown slug, so it stays a 404" do
    get "/nope"

    expect(response).to have_http_status(:not_found)
  end

  # An old permalink must reach the post in one hop, not through the slash-less
  # form first.
  it "sends an imported redirect straight to its target" do
    create(:post, slug: "2016-year-in-review")
    Redirect.create!(from_path: "/old-name", to_path: "/2016-year-in-review/")

    get "/old-name"

    expect(response).to redirect_to("/2016-year-in-review/")
    follow_redirect!
    expect(response).to have_http_status(:ok)
  end

  describe "an archive" do
    it "redirects a category to the path with the trailing slash" do
      create(:category, slug: "ai")

      get "/category/ai"

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to("/category/ai/")
    end

    it "redirects a tag to the path with the trailing slash" do
      create(:tag, slug: "llm")

      get "/tag/llm"

      expect(response).to redirect_to("/tag/llm/")
    end

    it "answers a category and a tag at the path with the trailing slash" do
      create(:category, slug: "ai")
      create(:tag, slug: "llm")

      get "/category/ai/"
      expect(response).to have_http_status(:ok)

      get "/tag/llm/"
      expect(response).to have_http_status(:ok)
    end

    # WordPress wrote months with two digits. A one-digit month is the same
    # archive under a second address.
    it "redirects a month to the two-digit form with the trailing slash" do
      get "/2016/1/"

      expect(response).to redirect_to("/2016/01/")

      get "/2016/01"

      expect(response).to redirect_to("/2016/01/")
    end

    it "answers a month at its canonical path, and names that path" do
      create(:post, published_at: Time.utc(2016, 1, 15))

      get "/2016/01/"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<link rel="canonical" href="http://www.example.com/2016/01/">')
    end

    it "still 404s an unknown category" do
      get "/category/nope"

      expect(response).to have_http_status(:not_found)
    end
  end
end
