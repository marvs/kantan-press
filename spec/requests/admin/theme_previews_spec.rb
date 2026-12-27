require "rails_helper"

# The page inside the frame on a theme's settings page.
RSpec.describe "Admin::ThemePreviews" do
  let(:themes_root) { Pathname.new(theme_tmpdir) }

  let(:accent) { { "key" => "accent_color", "type" => "color", "default" => "#57ad68" } }
  let(:word_count) { { "key" => "show_word_count", "type" => "boolean", "default" => true } }

  before do
    allow(Themes::Registry).to receive_messages(builtin_root: themes_root, uploaded_root: themes_root)
    install("independent")
  end

  def install(slug, templates = {})
    write_theme(slug: slug, parent: themes_root, manifest: { "settings" => [ accent, word_count ] }, templates: {
      "layout" => "<html><head></head><body>#{slug} {{ content_for_layout }}</body></html>",
      "index" => "HOME {{ settings.accent_color }} {{ settings.show_word_count }}" \
                 "{% for post in posts %} [{{ post.title }}]{% endfor %}",
      "post" => "POST {{ settings.accent_color }} [{{ post.title }}]"
    }.merge(templates))
  end

  def preview(slug = "independent", **params) = get(admin_theme_preview_path(slug, **params))

  it "sends an anonymous visitor to sign in" do
    preview

    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in }

    it "shows the home page with the saved settings" do
      create(:theme, slug: "independent", settings: { "accent_color" => "#112233" })
      create(:post, title: "Tadaima")
      create(:post, :draft, title: "Not yet")

      preview

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("independent HOME #112233 true [Tadaima]")
      expect(response.body).not_to include("Not yet")
    end

    it "shows the values in the form before they are saved, and saves nothing" do
      expect { preview(settings: { accent_color: "#3F7FC4", show_word_count: "0" }) }.not_to change(Theme, :count)

      expect(response.body).to include("HOME #3f7fc4 false")
    end

    # A value goes into the theme's CSS as it is, so only one that Save would
    # accept may reach it.
    it "leaves out a value or a setting that Save would refuse" do
      create(:theme, slug: "independent", settings: { "accent_color" => "#112233" })

      preview(settings: { accent_color: "red; } body { display: none", rogue: "1" })
      expect(response.body).to include("HOME #112233 true")

      preview(settings: "x")
      expect(response.body).to include("HOME #112233 true")

      preview(settings: { accent_color: { "a" => "#000000" }, show_word_count: [ "0" ] })
      expect(response.body).to include("HOME #112233 true")
    end

    # Look before you switch.
    it "shows a theme that is not the active one, and leaves the active one alone" do
      install("downloaded")

      preview("downloaded", settings: { accent_color: "#000001" })
      expect(response.body).to include("downloaded HOME #000001")

      get root_path
      expect(response.body).to include("independent HOME #57ad68")
    end

    it "answers 404 for a theme that is not installed" do
      preview("ghost")

      expect(response).to have_http_status(:not_found)
    end

    describe "the page of a post" do
      it "shows the newest post that has a cover image, because a setting can be about that" do
        create(:post, title: "Newest", published_at: 1.day.ago)
        create(:post, title: "With a cover", published_at: 2.days.ago, featured_media_item: create(:media_item, :stored))
        create(:post, title: "Older, with a cover", published_at: 3.days.ago, featured_media_item: create(:media_item, :stored))
        create(:post, :draft, title: "Draft", featured_media_item: create(:media_item, :stored))
        create(:post, :page, title: "About", featured_media_item: create(:media_item, :stored))

        preview(view: "post")

        expect(response.body).to include("POST #57ad68 [With a cover]")
      end

      it "shows the newest post when none has a cover that can show" do
        create(:post, title: "Older", published_at: 2.days.ago)
        create(:post, title: "Newest", published_at: 1.day.ago, featured_media_item: create(:media_item))

        preview(view: "post", settings: { accent_color: "#000001" })

        expect(response.body).to include("POST #000001 [Newest]")
      end

      it "shows the home page on a site with no posts, and for a view it does not know" do
        preview(view: "post")
        expect(response.body).to include("HOME")

        preview(view: "bogus")
        expect(response.body).to include("HOME")
      end
    end

    # A theme from the internet is untrusted, and a preview comes before the
    # decision to use it. Its script must not run with the admin's session.
    describe "what the theme can do in the preview" do
      it "runs no script, wherever the page is opened, and shows only inside this site" do
        preview

        expect(response.headers["Content-Security-Policy"]).to eq("sandbox allow-same-origin; frame-ancestors 'self'")
      end

      it "sends its links to a new tab, which the sandbox does not open" do
        create(:post)

        [ "home", "post" ].each do |view|
          preview(view: view)

          expect(response.body).to include('<base target="_blank"></head>'), view
        end
      end
    end

    # The public site has its own pages to show instead of a broken theme. Here
    # the point is to find out, before a reader does.
    it "says what is wrong with a theme that cannot show the page" do
      install("downloaded", "index" => "{{ 'x' | no_such_filter: }", "post" => "{% include 'nothing' %}")
      create(:post)

      allow(Rails.env).to receive(:production?).and_return(true)
      { "home" => "Liquid syntax error", "post" => "Liquid error" }.each do |view, message|
        preview("downloaded", view: view)

        expect(response).to have_http_status(:unprocessable_content), view
        expect(response.media_type).to eq("text/plain")
        expect(response.body).to start_with("This theme cannot show this page. #{message}")
        expect(response.headers["Content-Security-Policy"]).to start_with("sandbox")
      end
    end
  end
end
