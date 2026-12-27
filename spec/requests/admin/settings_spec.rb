require "rails_helper"

RSpec.describe "Admin::Settings" do
  before { SiteSetting.reset_cache! }

  it "keeps the settings page behind the login" do
    get admin_settings_path

    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in }

    # The admin wears the site's icon too, so an admin tab and a site tab look
    # like the same property.
    it "links an uploaded favicon in the admin layout" do
      favicon_root
      install_favicon(extension: ".png")

      get admin_settings_path

      expect(response.body).to match(%r{<link rel="icon" href="/favicon\?v=\d+" type="image/png">})
    end

    def page = Nokogiri::HTML5(response.body)
    def form = page.at_css("main form[action='#{admin_settings_path}']")

    # What the field tells the owner, below it.
    def note(id) = form.at_css("##{id}").parent.at_css(".hint, .field-error")

    it "groups the settings, and says what each group is for" do
      get admin_settings_path

      expect(page.at_css("h1").text).to eq("Settings")
      expect(form.css("h2").map(&:text)).to eq([ "Site", "Comments", "Visitor counts" ])
      expect(page.css("main h2").last.text).to eq("Favicon")
    end

    # One button saves the three groups, so it is the only one in the form.
    it "gives every field a name of its own, and one button" do
      get admin_settings_path

      expect(form.css("label[for]").to_h { |label| [ label.text.squish, form.at_css("##{label["for"]}")["name"] ] }).to eq(
        "Site title" => "settings[site_title]", "Tagline" => "settings[site_description]",
        "Posts per page" => "settings[posts_per_page]", "Google Analytics ID" => "settings[google_analytics_id]",
        "Publish new comments at once" => "settings[publish_new_comments]"
      )
      expect(form.css("[type=submit]").map { |button| button["value"] }).to eq([ "Save settings" ])
    end

    it "shows the current values" do
      SiteSetting.set(:site_title, "Tech and FI")
      SiteSetting.set(:site_description, "Notes on code and money")

      get admin_settings_path

      expect(response.body).to include('value="Tech and FI"', "Notes on code and money")
    end

    it "appears in the admin navigation" do
      get admin_posts_path

      expect(response.body).to include(admin_settings_path)
    end

    it "saves the site title and tagline" do
      patch admin_settings_path, params: { settings: { site_title: "Tech and FI", site_description: "Notes" } }

      expect(response).to redirect_to(admin_settings_path)
      expect(KantanPress::Config.site_title).to eq("Tech and FI")
      expect(KantanPress::Config.site_description).to eq("Notes")
    end

    it "shows the new title on the public site" do
      patch admin_settings_path, params: { settings: { site_title: "Tech and FI" } }
      SiteSetting.reset_cache!

      get root_path

      expect(response.body).to include("Tech and FI")
      expect(response.body).not_to include("<title>Kantan Press</title>")
    end

    it "escapes a title containing markup" do
      patch admin_settings_path, params: { settings: { site_title: "<script>alert(1)</script>" } }
      SiteSetting.reset_cache!

      get root_path

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).to include("&lt;script&gt;")
    end

    it "falls back to the default when the title is cleared" do
      SiteSetting.set(:site_title, "Tech and FI")

      patch admin_settings_path, params: { settings: { site_title: "" } }
      SiteSetting.reset_cache!

      expect(KantanPress::Config.site_title).to eq("Kantan Press")
    end

    describe "posts per page" do
      it "changes how many posts the index shows" do
        create_list(:post, 5)

        patch admin_settings_path, params: { settings: { posts_per_page: "2" } }
        SiteSetting.reset_cache!
        get root_path

        # The newest post has a panel of its own, then come cards and rows. Each is
        # one article, whichever of the three it is.
        expect(response.body.scan("<article").size).to eq(2)
        expect(response.body).to include("Page 1 of 3")
      end

      it "refuses a value outside the allowed range" do
        patch admin_settings_path, params: { settings: { posts_per_page: "500" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(note("settings_posts_per_page").text.squish).to eq("Posts per page must be a whole number between 1 and 50.")
        expect(SiteSetting.get(:posts_per_page)).to be_nil
      end

      it "says the range before anyone goes over it" do
        get admin_settings_path

        expect(note("settings_posts_per_page").text.squish).to eq("Between 1 and 50.")
      end

      it "refuses something that is not a number" do
        patch admin_settings_path, params: { settings: { posts_per_page: "lots" } }

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "refuses an uploaded file rather than raising" do
        file = Rack::Test::UploadedFile.new(StringIO.new("x"), "text/plain", original_filename: "count.txt")

        patch admin_settings_path, params: { settings: { posts_per_page: file } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(SiteSetting.get(:posts_per_page)).to be_nil
      end
    end

    describe "the Google Analytics ID" do
      it "saves it and shows it again" do
        patch admin_settings_path, params: { settings: { google_analytics_id: "G-ABC1234567" } }

        expect(response).to redirect_to(admin_settings_path)
        follow_redirect!
        expect(response.body).to include('value="G-ABC1234567"')
      end

      # Copied out of the Google Analytics screen, it often brings a space.
      it "trims the space a paste brings with it" do
        patch admin_settings_path, params: { settings: { google_analytics_id: " G-ABC1234567 " } }

        expect(SiteSetting.get(:google_analytics_id)).to eq("G-ABC1234567")
      end

      it "can be cleared again" do
        SiteSetting.set(:google_analytics_id, "G-ABC1234567")

        patch admin_settings_path, params: { settings: { google_analytics_id: "" } }

        expect(response).to redirect_to(admin_settings_path)
        expect(SiteSetting.get(:google_analytics_id)).to be_nil
      end

      it "refuses an ID from another Google product, and saves nothing" do
        patch admin_settings_path, params: { settings: { site_title: "Tech and FI", google_analytics_id: "UA-12345-1" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(note("settings_google_analytics_id").text.squish).to eq("Google Analytics ID must look like G-XXXXXXXXXX.")
        expect(form.at_css("#settings_google_analytics_id")["value"]).to eq("UA-12345-1")
        expect(SiteSetting.get(:google_analytics_id)).to be_nil
        expect(SiteSetting.get(:site_title)).to be_nil
      end

      it "refuses an uploaded file rather than raising" do
        file = Rack::Test::UploadedFile.new(StringIO.new("x"), "text/plain", original_filename: "id.txt")

        patch admin_settings_path, params: { settings: { google_analytics_id: file } }

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "leaves the admin itself untracked" do
        SiteSetting.set(:google_analytics_id, "G-ABC1234567")

        get admin_posts_path

        expect(response.body).not_to include("googletagmanager.com")
      end
    end

    describe "publish new comments at once" do
      def checkbox = response.body[/<input[^>]*id="settings_publish_new_comments"[^>]*>/].to_s

      it "is off until the admin turns it on" do
        get admin_settings_path

        expect(checkbox).to include('type="checkbox"')
        expect(checkbox).not_to include("checked")
      end

      it "can be turned on" do
        patch admin_settings_path, params: { settings: { publish_new_comments: "1" } }

        expect(SiteSetting.get(:publish_new_comments)).to eq("1")
        follow_redirect!
        expect(checkbox).to include("checked")
      end

      # The form sends a hidden "0" for an unticked box. Stored as "0", not
      # cleared, so it wins over KANTAN_PUBLISH_NEW_COMMENTS.
      it "can be turned off again" do
        SiteSetting.set(:publish_new_comments, "1")

        patch admin_settings_path, params: { settings: { publish_new_comments: "0" } }

        expect(SiteSetting.get(:publish_new_comments)).to eq("0")
        expect(KantanPress::Config.publish_new_comments?).to be(false)
      end

      it "stores anything but \"1\" as off" do
        patch admin_settings_path, params: { settings: { publish_new_comments: "yes" } }

        expect(SiteSetting.get(:publish_new_comments)).to eq("0")
      end

      it "says why posts have no form while the Turnstile keys are missing" do
        get admin_settings_path

        expect(response.body).to include("KANTAN_TURNSTILE_SITE_KEY", "KANTAN_TURNSTILE_SECRET_KEY")
      end

      it "does not mention the keys once both are set" do
        allow(KantanPress::Config).to receive_messages(turnstile_site_key: "site", turnstile_secret_key: "secret")

        get admin_settings_path

        expect(response.body).not_to include("KANTAN_TURNSTILE_SITE_KEY")
      end
    end

    it "ignores a key that is not a known setting" do
      patch admin_settings_path, params: { settings: { site_title: "Tech and FI", s3_secret_access_key: "stolen" } }

      expect(SiteSetting.get(:s3_secret_access_key)).to be_nil
      expect(SiteSetting.get(:site_title)).to eq("Tech and FI")
    end
  end
end
