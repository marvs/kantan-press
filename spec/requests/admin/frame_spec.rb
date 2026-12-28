require "rails_helper"

# What stands around every admin page: the rail with the sections, the message
# after an action, and the stylesheets.
RSpec.describe "the admin's frame" do
  let(:page) { Nokogiri::HTML5(response.body) }
  let(:rail) { page.at_css(".rail") }

  def rail_link(text) = rail.css("a").find { |link| link.text.squish == text }

  before { sign_in }

  it "names the site, and opens it in another tab" do
    SiteSetting.set(:site_title, "Tea & <b>Code</b>")
    Current.reset

    get admin_posts_path

    expect(rail.at_css(".rail__name").text).to eq("Tea & <b>Code</b>")
    expect(rail_link("View site").to_h).to include("href" => root_path, "target" => "_blank")
  end

  it "marks the section a page belongs to, and no other" do
    {
      admin_posts_path => "Posts", new_admin_post_path => "Posts", admin_media_items_path => "Media",
      admin_comments_path => "Comments", admin_themes_path => "Themes", edit_admin_theme_path("independent") => "Themes",
      new_admin_import_path => "Import", admin_settings_path => "Settings", admin_profile_path => "Profile"
    }.each do |path, section|
      get path

      current = Nokogiri::HTML5(response.body).css(".rail [aria-current]").map { |link| link.text.squish }
      expect(current).to eq([ section ]), "#{path} marks #{current}"
    end
  end

  it "keeps the account at the end: the profile, and a way out" do
    get admin_posts_path

    account = rail.at_css(".rail__account")
    expect(account.at_css("a")["href"]).to eq(admin_profile_path)
    expect(account.at_css("form")["action"]).to eq(session_path)
    expect(account.at_css("form [name=_method]")["value"]).to eq("delete")
    expect(account.at_css("form button").text).to eq("Sign out")
  end

  # An icon repeats the word beside it, so a screen reader skips it.
  it "hides the icons from a screen reader" do
    get admin_posts_path

    icons = rail.css(".rail__nav svg")
    expect(icons.size).to eq(6)
    expect(icons.map { |icon| icon["aria-hidden"] }.uniq).to eq([ "true" ])
  end

  describe "the message after an action" do
    it "is announced, inside the page" do
      patch admin_settings_path, params: { settings: { site_title: "Tea" } }
      follow_redirect!

      message = page.at_css("main [role=status]")
      expect(message.text.strip).to eq("Settings saved.")
    end

    it "is announced at once when something went wrong" do
      post admin_themes_path
      follow_redirect!

      expect(page.at_css("main [role=alert]").text.strip).to eq("Choose a theme .zip first.")
    end

    it "is not there otherwise" do
      get admin_posts_path

      expect(page.css("main .flash")).to be_empty
    end

    # It travels in the session cookie, and the answer to any other request writes
    # that cookie again. One that arrives in the middle of a save took the message
    # away. So a request that runs beside the page gets no cookie back.
    describe "with requests beside the page" do
      # In a before rather than an around: it has to start after sign_in, whose
      # own request carries no token. The token is what makes a page use the session.
      before { ActionController::Base.allow_forgery_protection = true }
      after { ActionController::Base.allow_forgery_protection = false }

      def writes_the_session? = response.cookies.key?(Rails.application.config.session_options[:key])

      def as_a_script
        get admin_posts_path
        { "Accept" => "application/json", "X-CSRF-Token" => page.at_css("meta[name=csrf-token]")["content"] }
      end

      it "leaves the session to a page that somebody opens" do
        get admin_posts_path

        expect(writes_the_session?).to be(true)
      end

      it "is safe from a page that Turbo asks for when the mouse is on its link" do
        get admin_posts_path, headers: { "X-Sec-Purpose" => "prefetch" }

        expect(response).to have_http_status(:ok)
        expect(writes_the_session?).to be(false)
      end

      it "is safe from an autosave, and from the end of one" do
        record = create(:post)
        headers = as_a_script

        put admin_post_autosave_path(post_id: record.id, page_token: "tab"), params: { post: { title: "Typed" } }, headers: headers
        expect(response).to have_http_status(:ok)
        expect(writes_the_session?).to be(false)

        delete admin_post_autosave_path(post_id: record.id, page_token: "tab"), headers: headers
        expect(response).to have_http_status(:no_content)
        expect(writes_the_session?).to be(false)
      end

      it "is safe from an image on its way to the library" do
        post upload_admin_media_items_path, headers: as_a_script

        expect(response).to have_http_status(:unprocessable_content)
        expect(writes_the_session?).to be(false)
      end

      # A post has the comment form, and the form has a token.
      it "is safe from the preview of a theme" do
        allow(KantanPress::Config).to receive_messages(turnstile_site_key: "site-key", turnstile_secret_key: "secret-key")
        create(:post)

        get admin_theme_preview_path("independent", view: "post")

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("authenticity_token")
        expect(writes_the_session?).to be(false)
      end
    end
  end

  describe "the stylesheets" do
    def sheets(path)
      get path
      Nokogiri::HTML5(response.body).css("link[rel=stylesheet]").map { |link| link["href"][%r{/assets/([a-z]+)-}, 1] }
    end

    # The admin's rules for buttons and fields once reached the public ERB views,
    # which then had to out-specify them.
    it "keeps the admin's apart from the ones the public pages use" do
      no_theme = Pathname.new(theme_tmpdir)
      allow(Themes::Registry).to receive_messages(builtin_root: no_theme, uploaded_root: no_theme)

      expect(sheets(admin_posts_path)).to eq(%w[fonts admin])
      expect(sheets(root_path)).to eq(%w[fonts application])
    end

    # The way into the admin looks like the admin.
    it "gives the sign-in page the admin's" do
      delete session_path

      expect(sheets(new_session_path)).to eq(%w[fonts admin])
    end
  end
end
