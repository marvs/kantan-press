require "rails_helper"

# The head metadata a search engine or a link preview reads. The public site has
# two render paths, the active theme and the ERB views it falls back to, and
# both must carry the same tags.
RSpec.describe "search engine metadata" do
  let(:author) { create(:user, email_address: "marvin@example.com", display_name: "Marvin Baltazar") }

  def head = response.body[%r{<head>.*?</head>}m]

  def structured_data
    Nokogiri::HTML(head).css('script[type="application/ld+json"]').map { |script| JSON.parse(script.text) }
  end

  def create_post(**attributes)
    create(:post, {
      slug: "index-funds", title: "Index Funds", author: author,
      content: "<!-- wp:paragraph -->\n<p>Buy the whole market &amp; hold.</p>\n<!-- /wp:paragraph -->",
      published_at: Time.utc(2026, 7, 30, 14, 47)
    }.merge(attributes))
  end

  shared_examples "the head of a post" do
    it "describes the post for a link preview" do
      create_post

      get "/index-funds/"

      expect(head).to include('<meta property="og:description" content="Buy the whole market &amp; hold.">')
    end

    it "gives the time the post was published, in UTC" do
      create_post

      get "/index-funds/"

      expect(head).to include('<meta property="article:published_time" content="2026-07-30T14:47:00Z">')
    end

    # A page carries og:type "article" as a post does, and article:* belongs
    # with that type.
    it "gives a page its published time too" do
      create_post(post_type: :page, slug: "about")

      get "/about/"

      expect(head).to include('<meta property="article:published_time" content="2026-07-30T14:47:00Z">')
    end

    it "carries the post's structured data once, in the head" do
      create_post

      get "/index-funds/"

      expect(structured_data.size).to eq(1)
      expect(structured_data.first).to include("@type" => "BlogPosting", "headline" => "Index Funds",
                                               "mainEntityOfPage" => "http://www.example.com/index-funds/")
    end

    it "carries no structured data on a page" do
      create_post(post_type: :page, slug: "about")

      get "/about/"

      expect(structured_data).to be_empty
    end

    # Both go in before </head>. Adding one must not push out the other.
    it "carries it alongside the analytics tag" do
      SiteSetting.set(:google_analytics_id, "G-ABC1234567")
      create_post

      get "/index-funds/"

      expect(head).to include("googletagmanager.com/gtag/js?id=G-ABC1234567")
      expect(structured_data.size).to eq(1)
    end
  end

  describe "through the Independent theme" do
    include_examples "the head of a post"

    it "describes the home page with the site description" do
      allow(KantanPress::Config).to receive(:site_description).and_return("On code & money")

      get root_path

      expect(head).to include('<meta property="og:description" content="On code &amp; money">')
      expect(head).not_to include("article:published_time")
      expect(structured_data).to be_empty
    end
  end

  # In production a broken theme falls back to the ERB view. The themed HTML,
  # and the structured data put into it, are discarded, so the ERB view's copy
  # is the only one.
  it "carries the structured data once when a broken theme falls back to ERB in production" do
    root = Pathname.new(theme_tmpdir)
    allow(Themes::Registry).to receive_messages(builtin_root: root, uploaded_root: root)
    write_theme(slug: "independent", parent: root,
                templates: { "layout" => "<html><head></head><body>{{ content_for_layout }}</body></html>",
                             "post" => "{{ post.title }" }) # unclosed output tag
    allow(Rails.env).to receive(:production?).and_return(true)
    allow(Rails.logger).to receive(:error)
    create_post

    get "/index-funds/"

    expect(response.body).to include("post-article")
    expect(structured_data.size).to eq(1)
  end

  describe "through the ERB views" do
    before do
      empty = Pathname.new(theme_tmpdir)
      allow(Themes::Registry).to receive_messages(builtin_root: empty, uploaded_root: empty)
    end

    include_examples "the head of a post"

    # The layout put the escaped title into a plain string, and escaped it again.
    it "escapes the title once in the browser tab" do
      create(:post, slug: "pets", title: "Cats & dogs")

      get "/pets/"

      expect(response.body).to include("<title>Cats &amp; dogs - ")
    end
  end
end
