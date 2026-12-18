require "rails_helper"

RSpec.describe "Google Analytics on the public site" do
  let(:themes_root) { Pathname.new(theme_tmpdir) }
  let(:loader) { "https://www.googletagmanager.com/gtag/js?id=G-ABC1234567" }

  before do
    allow(Themes::Registry).to receive_messages(builtin_root: themes_root, uploaded_root: themes_root)
    SiteSetting.set(:google_analytics_id, "G-ABC1234567")
  end

  # Nothing in this layout mentions analytics, which is the point: an imported
  # theme that has never heard of it is still tracked.
  def install_theme(layout: "<html><head><title>T</title></head><body>{{ content_for_layout }}</body></html>", **templates)
    write_theme(slug: "independent", parent: themes_root,
                templates: { "layout" => layout, **templates.transform_keys(&:to_s) })
  end

  describe "through a theme" do
    it "puts the tag in the head of every kind of page" do
      install_theme
      post = create(:post, slug: "hello", categories: [ create(:category, slug: "ai") ],
                    tags: [ create(:tag, slug: "llm") ], published_at: Time.utc(2016, 12, 15))
      create(:post, :page, slug: "about")

      [ root_path, "/#{post.slug}/", "/about/", "/category/ai/", "/tag/llm/", "/2016/12/", search_path(q: "x") ].each do |path|
        get path

        head = response.body[/<head>.*?<\/head>/m]
        expect(head).to include(loader), "#{path} is not tracked"
        expect(response.body.scan(loader).size).to eq(1), "#{path} is tracked more than once"
      end
    end

    it "only touches the document's own head, not one quoted in a post" do
      install_theme(post: "{{ post.body_html }}")
      create(:post, slug: "hello", content: "<pre></head></pre>")

      get "/hello/"

      expect(response.body.scan(loader).size).to eq(1)
      expect(response.body).to include("<pre></head></pre>")
    end

    it "finds a closing head tag however it is written" do
      install_theme(layout: "<HTML><HEAD><TITLE>T</TITLE></HEAD><BODY>{{ content_for_layout }}</BODY></HTML>")

      get root_path

      expect(response.body).to include(loader)
    end

    it "adds nothing when no ID is set" do
      install_theme
      SiteSetting.set(:google_analytics_id, "")

      get root_path

      expect(response.body).not_to include("googletagmanager.com")
    end

    # Everyone with an account is an admin here, so a signed-in visit is the
    # author checking their own work.
    it "does not count a signed-in visit" do
      install_theme
      sign_in

      get root_path

      expect(response.body).not_to include("googletagmanager.com")
    end
  end

  describe "through the ERB views" do
    it "tracks a page rendered without a theme" do
      create(:post, slug: "hello")

      get "/hello/"

      expect(response.body[/<head>.*?<\/head>/m]).to include(loader)
    end

    it "tracks a page once when a broken theme falls back to ERB in production" do
      allow(Rails.env).to receive(:production?).and_return(true)
      allow(Rails.logger).to receive(:error)
      install_theme(post: "{{ post.title }") # unclosed output tag
      create(:post, slug: "hello")

      get "/hello/"

      expect(response.body.scan(loader).size).to eq(1)
    end

    it "does not count a signed-in visit" do
      sign_in

      get root_path

      expect(response.body).not_to include("googletagmanager.com")
    end

    it "leaves the sign-in page alone" do
      get new_session_path

      expect(response.body).not_to include("googletagmanager.com")
    end
  end

  it "leaves the Atom feed alone" do
    create(:post)

    get feed_path

    expect(response.body).not_to include("googletagmanager.com")
  end
end
