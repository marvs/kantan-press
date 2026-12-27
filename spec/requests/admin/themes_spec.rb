require "rails_helper"

RSpec.describe "Admin::Themes" do
  let(:builtin_root) { Pathname.new(theme_tmpdir).join("builtin") }
  let(:uploaded_root) { Pathname.new(theme_tmpdir).join("themes") }

  let(:accent) { { "key" => "accent_color", "type" => "color", "label" => "Accent colour", "default" => "#57ad68" } }
  let(:word_count) { { "key" => "show_word_count", "type" => "boolean", "label" => "Show word count", "default" => true } }
  let(:body_font) do
    { "key" => "body_font", "type" => "select", "label" => "Body font", "default" => "serif",
      "options" => [ { "value" => "serif", "label" => "Serif" }, { "value" => "sans", "label" => "Sans" } ] }
  end

  before do
    FileUtils.mkdir_p([ builtin_root, uploaded_root ])
    allow(Themes::Registry).to receive_messages(builtin_root: builtin_root, uploaded_root: uploaded_root)
    write_theme(slug: "independent", parent: builtin_root,
                manifest: { "name" => "Independent", "settings" => [ accent, word_count, body_font ] })
  end

  describe "authentication" do
    it "keeps every themes action behind the login" do
      get admin_themes_path
      expect(response).to redirect_to(new_session_path)

      post activate_admin_theme_path("independent")
      expect(response).to redirect_to(new_session_path)

      get edit_admin_theme_path("independent")
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in }

    describe "GET index" do
      def page = Nokogiri::HTML5(response.body)
      def cards = page.css("main .theme").to_h { |card| [ card.at_css("h2, h3").text, card ] }
      def actions(name) = cards.fetch(name).css(".theme__actions a, .theme__actions button").map(&:text)

      def install(slug, **manifest)
        write_theme(slug: slug, parent: uploaded_root, manifest: { "name" => slug.capitalize, "settings" => [] }.merge(manifest))
      end

      it "leads with the active theme, and has the others below it" do
        install("another", "author" => "Theme Maker")

        get admin_themes_path

        expect(cards.keys).to eq(%w[Independent Another])
        expect(cards["Independent"].text.squish).to include("Active theme, version 1.0.0, ships with Kantan Press")
        expect(cards["Another"].text.squish).to include("Not active, version 1.0.0, by Theme Maker")
        expect(page.css("main h2").map(&:text)).to eq([ "Independent", "Other themes", "Install a theme" ])
      end

      it "has no heading for other themes when there are none" do
        get admin_themes_path

        expect(page.css("main h2").map(&:text)).to eq([ "Independent", "Install a theme" ])
      end

      it "offers what can be done with each theme" do
        install("another")
        get admin_themes_path

        expect(actions("Independent")).to eq([ "Settings" ])
        expect(actions("Another")).to eq(%w[Activate Preview Uninstall])

        post activate_admin_theme_path("another")
        get admin_themes_path

        # A theme that ships with the app cannot be uninstalled, and this one has
        # no settings to change.
        expect(cards.keys).to eq(%w[Another Independent])
        expect(actions("Another")).to eq([ "Preview" ])
        expect(actions("Independent")).to eq(%w[Activate Preview])
      end

      it "asks before it uninstalls a theme" do
        install("another")

        get admin_themes_path

        form = cards["Another"].at_css("form[action='#{admin_theme_path("another")}']")
        expect(form["data-turbo-confirm"]).to eq("Uninstall Another? Its files are deleted.")
      end

      it "shows a screenshot, and the url it builds actually serves one" do
        builtin_root.join("independent", "screenshot.svg")
                    .write("<svg xmlns='http://www.w3.org/2000/svg'/>")

        get admin_themes_path
        expect(cards["Independent"].at_css("img")["src"]).to eq(theme_screenshot_path("independent"))

        get theme_screenshot_path("independent")
        expect(response).to have_http_status(:ok)
      end

      it "says so when a theme ships no screenshot" do
        get admin_themes_path

        expect(cards["Independent"].text).to include("No screenshot")
      end

      it "appears in the admin navigation" do
        get admin_posts_path

        expect(response.body).to include(admin_themes_path)
      end
    end

    describe "activating" do
      before { write_theme(slug: "downloaded", parent: uploaded_root, manifest: { "name" => "Downloaded" }) }

      it "makes a theme active" do
        post activate_admin_theme_path("downloaded")

        expect(response).to redirect_to(admin_themes_path)
        expect(Theme.find_by(slug: "downloaded")).to be_active
        expect(Theme.selection.bundle.slug).to eq("downloaded")
      end

      it "leaves only one theme active" do
        post activate_admin_theme_path("downloaded")
        post activate_admin_theme_path("independent")

        expect(Theme.where(active: true).pluck(:slug)).to eq([ "independent" ])
      end

      it "refuses a theme that is not installed" do
        post activate_admin_theme_path("ghost")

        expect(response).to redirect_to(admin_themes_path)
        expect(Theme.count).to eq(0)
      end
    end

    describe "installing a zip" do
      def upload(zip_path, overwrite: nil)
        post admin_themes_path, params: {
          file: Rack::Test::UploadedFile.new(zip_path.to_s, "application/zip"),
          overwrite: overwrite
        }.compact
      end

      it "installs a valid theme" do
        upload(build_theme_zip(zip_entries_for(slug: "downloaded", manifest: { "name" => "Downloaded" })))

        expect(response).to redirect_to(admin_themes_path)
        expect(Themes::Registry.find("downloaded")).to be_present
      end

      describe "when the archive is refused" do
        def refusal = Nokogiri::HTML5(response.body).at_css(".errors[role=alert]").text.squish

        it "re-renders with the reason" do
          entries = zip_entries_for(slug: "downloaded").merge("hack.rb" => "system('rm -rf /')")

          upload(build_theme_zip(entries))

          expect(response).to have_http_status(:unprocessable_content)
          expect(refusal).to eq("That theme was not installed. hack.rb is not a file a theme may contain.")
          expect(Themes::Registry.find("downloaded")).to be_nil
        end

        # On the server, Templates/index.liquid is another file.
        it "writes a file name as it is, and a reason in words as a sentence" do
          upload(build_theme_zip(zip_entries_for(slug: "downloaded").except("templates/index.liquid")))
          expect(refusal).to include("templates/index.liquid is missing.")

          upload(build_theme_zip({ "readme.md" => "no theme here" }))
          expect(refusal).to end_with("The archive has no theme.json at its root.")

          upload(build_theme_zip(zip_entries_for(slug: "downloaded").merge(" hack.rb" => "")))
          expect(refusal).to end_with("hack.rb is not a file a theme may contain.")
        end
      end

      it "asks for a file when none was chosen" do
        post admin_themes_path

        expect(response).to redirect_to(admin_themes_path)
        expect(flash[:alert]).to be_present
      end

      it "refuses to overwrite an installed theme unless asked, then allows it" do
        upload(build_theme_zip(zip_entries_for(slug: "downloaded", manifest: { "version" => "1.0.0" })))

        upload(build_theme_zip(zip_entries_for(slug: "downloaded", manifest: { "version" => "2.0.0" })))
        expect(Themes::Registry.find("downloaded").version).to eq("1.0.0")

        upload(build_theme_zip(zip_entries_for(slug: "downloaded", manifest: { "version" => "2.0.0" })), overwrite: "1")
        expect(Themes::Registry.find("downloaded").version).to eq("2.0.0")
      end
    end

    describe "uninstalling" do
      before { write_theme(slug: "downloaded", parent: uploaded_root, manifest: { "name" => "Downloaded" }) }

      it "removes an uploaded theme" do
        delete admin_theme_path("downloaded")

        expect(response).to redirect_to(admin_themes_path)
        expect(Themes::Registry.find("downloaded")).to be_nil
      end

      it "refuses to remove the active theme" do
        post activate_admin_theme_path("downloaded")

        delete admin_theme_path("downloaded")

        expect(flash[:alert]).to eq("Downloaded is the active theme; switch to another one first.")
        expect(Themes::Registry.find("downloaded")).to be_present
      end

      it "refuses to remove a theme that ships with the app" do
        delete admin_theme_path("independent")

        expect(flash[:alert]).to eq("Independent ships with the app and cannot be uninstalled.")
        expect(Themes::Registry.find("independent")).to be_present
      end
    end

    # theme.json comes from whoever made the theme, and an uploaded theme is
    # untrusted. A javascript: href would run on the admin's origin, with the
    # admin's session, on a click.
    describe "the theme's author link" do
      def theme_by(author_url)
        write_theme(slug: "downloaded", parent: uploaded_root,
                    manifest: { "name" => "Downloaded", "author" => "Theme Maker", "author_url" => author_url })
        get edit_admin_theme_path("downloaded")
      end

      it "links the author's name to an http or https address" do
        theme_by("https://example.com/maker")

        expect(response.body).to match(%r{<a[^>]*href="https://example.com/maker"[^>]*>Theme Maker</a>})
      end

      it "shows the name without a link for any other address" do
        theme_by("javascript:alert(document.cookie)")

        expect(response.body).to include("Theme Maker")
        expect(response.body).not_to include("javascript:alert")
      end
    end

    describe "settings" do
      def page = Nokogiri::HTML5(response.body)
      def form = page.at_css("form[data-theme-settings]")

      def theme_with(*settings, **manifest)
        write_theme(slug: "independent", parent: builtin_root,
                    manifest: { "name" => "Independent", "settings" => settings }.merge(manifest))
        get edit_admin_theme_path("independent")
      end

      it "renders a field for every setting the theme declares, with its value" do
        create(:theme, slug: "independent", settings: { "accent_color" => "#112233", "body_font" => "sans", "show_word_count" => false })

        get edit_admin_theme_path("independent")

        expect(form.css("legend, .setting label.check").map { |name| name.text.squish }).to eq([ "Accent colour", "Show word count", "Body font" ])
        expect(form.at_css("input[type=color]").to_h).to include("name" => "settings[accent_color]", "value" => "#112233")
        expect(form.at_css("input[type=checkbox]").to_h).not_to include("checked")
        expect(form.css("input[type=radio][checked]").map { |radio| [ radio["name"], radio["value"] ] }).to eq([ [ "settings[body_font]", "sans" ] ])
      end

      it "offers the theme's own colours beside the colour picker, and marks the one in use" do
        theme_with(accent.merge("options" => [ { "value" => "#57ad68", "label" => "Green" }, { "value" => "#3f7fc4", "label" => "Blue" } ]))

        expect(form.css(".swatch").map { |swatch| [ swatch["aria-label"], swatch["value"], swatch["aria-pressed"], swatch["type"] ] })
          .to eq([ [ "Green", "#57ad68", "true", "button" ], [ "Blue", "#3f7fc4", "false", "button" ] ])
        # The buttons only set the picker, so the form sends the colour once.
        expect(form.css("[name='settings[accent_color]']").map(&:name)).to eq([ "input" ])
      end

      it "shows up to four options side by side, and more of them as a menu" do
        options = ->(size) { { "options" => ("a".."z").first(size), "default" => "a" } }

        theme_with(body_font.merge(options.(4)))
        expect([ form.css("input[type=radio]").size, form.css("select").size ]).to eq([ 4, 0 ])

        theme_with(body_font.merge(options.(5)))
        expect([ form.css("input[type=radio]").size, form.css("select option").size ]).to eq([ 0, 5 ])
      end

      # Enter in the form presses the first one.
      it "has Save as its first submit button, and keeps Reset in a form of its own" do
        get edit_admin_theme_path("independent")

        expect(form.at_css("[type=submit]")["value"]).to eq("Save settings")
        reset = page.css("button").find { |button| button.text == "Reset to defaults" }
        expect(page.at_css("form##{reset["form"]} [name=reset]")["value"]).to eq("1")
        expect(form.css("[name=reset]")).to be_empty
      end

      it "says which theme it is, and if the site wears it" do
        get edit_admin_theme_path("independent")
        expect(page.at_css("h1").text).to eq("Independent")
        expect(page.at_css(".page-head__note").text.squish).to eq("Active theme, version 1.0.0, ships with Kantan Press")

        write_theme(slug: "downloaded", parent: uploaded_root, manifest: { "name" => "Downloaded", "author" => "Theme Maker" })
        get edit_admin_theme_path("downloaded")
        expect(page.at_css(".page-head__note").text.squish).to eq("Not active, version 1.0.0, by Theme Maker")
      end

      it "says so when the theme has no settings, and still shows it" do
        theme_with

        expect(page.at_css("main").text).to include("This theme has no settings.")
        expect(page.css("form[data-theme-settings]")).to be_empty
        expect(page.css("iframe").size).to eq(1)
      end

      describe "the preview" do
        # The frame's own sandbox holds if the page in it ever goes elsewhere.
        it "is a frame that runs no script" do
          get edit_admin_theme_path("independent")

          expect(page.at_css("iframe").to_h).to include("src" => admin_theme_preview_path("independent", view: "home"),
                                                        "sandbox" => "allow-same-origin", "title" => "Preview")
        end

        it "has a tab for the home page and one for a post" do
          create(:post)

          get edit_admin_theme_path("independent")

          tabs = page.css(".preview .tabs a")
          expect(tabs.map(&:text)).to eq([ "Home page", "Post" ])
          expect(tabs.map { |tab| tab["href"] }).to eq([ admin_theme_preview_path("independent", view: "home"), admin_theme_preview_path("independent", view: "post") ])
          expect(tabs.map { |tab| tab["target"] }.uniq).to eq([ page.at_css("iframe")["name"] ])
          expect(tabs.map { |tab| tab["aria-current"] }).to eq([ "true", nil ])
        end

        it "has no tab for a post on a site without one" do
          create(:post, :draft)

          get edit_admin_theme_path("independent")

          expect(page.css(".preview .tabs a")).to be_empty
        end

        it "knows which setting shows on which page" do
          theme_with(accent, word_count.merge("preview" => "post"))

          expect(form.css("[data-preview-view]").map { |field| field["data-preview-view"] }).to eq([ "post" ])
        end
      end

      it "saves valid values" do
        patch admin_theme_path("independent"),
              params: { settings: { accent_color: "#101010", body_font: "sans", show_word_count: "0" } }

        expect(response).to redirect_to(edit_admin_theme_path("independent"))
        expect(Theme.find_by(slug: "independent").settings)
          .to eq("accent_color" => "#101010", "body_font" => "sans", "show_word_count" => false)
      end

      it "rejects a colour that is not a colour" do
        patch admin_theme_path("independent"), params: { settings: { accent_color: "red; background:url(x)" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(Theme.find_by(slug: "independent")&.settings).to be_blank
      end

      it "rejects a select value outside the declared options" do
        patch admin_theme_path("independent"), params: { settings: { body_font: "comic-sans" } }

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "rejects a key the theme never declared" do
        patch admin_theme_path("independent"),
              params: { settings: { accent_color: "#101010", rogue_key: "anything" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("rogue_key")
      end

      it "resets to the theme's defaults" do
        patch admin_theme_path("independent"), params: { settings: { accent_color: "#101010" } }
        patch admin_theme_path("independent"), params: { reset: "1" }

        expect(Theme.find_by(slug: "independent").settings).to eq({})
      end

      it "shows up on the public site" do
        write_theme(slug: "independent", parent: builtin_root,
                    manifest: { "name" => "Independent", "settings" => [ accent ] },
                    templates: { "layout" => "{{ content_for_layout }}", "post" => "accent={{ settings.accent_color }}" })
        create(:post, slug: "hello")

        patch admin_theme_path("independent"), params: { settings: { accent_color: "#101010" } }
        get "/hello/"

        expect(response.body).to include("accent=#101010")
      end
    end
  end
end
