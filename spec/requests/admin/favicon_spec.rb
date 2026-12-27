require "rails_helper"

RSpec.describe "Admin::Favicon" do
  before { favicon_root }

  it "keeps uploading behind the login" do
    post admin_favicon_path, params: { favicon: rack_upload("logo.png", png_bytes) }

    expect(response).to redirect_to(new_session_path)
    expect(Branding::Favicon.current).to be_nil
  end

  it "keeps removal behind the login" do
    install_favicon
    Current.reset

    delete admin_favicon_path

    expect(response).to redirect_to(new_session_path)
    expect(Branding::Favicon.current).not_to be_nil
  end

  context "when signed in" do
    before { sign_in }

    it "accepts an upload and reports it" do
      post admin_favicon_path, params: { favicon: rack_upload("logo.png", png_bytes) }

      expect(response).to redirect_to(admin_settings_path)
      follow_redirect!
      expect(response.body).to include("Favicon updated")
      expect(Branding::Favicon.current.extension).to eq(".png")
    end

    it "replaces one format with another" do
      post admin_favicon_path, params: { favicon: rack_upload("logo.svg", svg_bytes) }
      Current.reset
      post admin_favicon_path, params: { favicon: rack_upload("logo.png", png_bytes) }

      expect(Branding::Favicon.current.extension).to eq(".png")
      expect(favicon_root.join("favicon.svg")).not_to exist
    end

    it "removes one, putting the shipped mark back" do
      install_favicon
      Current.reset

      delete admin_favicon_path

      expect(response).to redirect_to(admin_settings_path)
      follow_redirect!
      expect(response.body).to include("Favicon removed")
      expect(Branding::Favicon.current).to be_nil
    end

    it "says why it refused an upload, and changes nothing" do
      install_favicon(extension: ".png")
      Current.reset

      post admin_favicon_path, params: { favicon: rack_upload("logo.svg", "<html>not an svg</html>") }
      follow_redirect!

      expect(Nokogiri::HTML5(response.body).at_css(".flash-alert").text).to eq("That file is not an SVG, whatever it is named.")
      expect(Branding::Favicon.current.extension).to eq(".png")
    end

    describe "on the settings page" do
      def favicon_panel = Nokogiri::HTML5(response.body).at_css("main form[action='#{admin_favicon_path}']").ancestors("section").first

      it "says what it takes, and shows the icon of now" do
        get admin_settings_path

        expect(favicon_panel.at_css("label[for=favicon]").text).to eq("Icon file")
        expect(favicon_panel.at_css("input[type=file]").to_h).to include("name" => "favicon", "id" => "favicon", "required" => "required")
        expect(favicon_panel.text).to include("PNG or SVG, up to 512 KB and 1024 × 1024 pixels.")
        expect(favicon_panel.at_css("img")["src"]).to eq("/icon.png")
      end

      it "offers to remove the owner's own icon, but not the one that ships with the app" do
        get admin_settings_path
        expect(favicon_panel.text).not_to include("Remove favicon")

        install_favicon
        Current.reset

        get admin_settings_path
        expect(favicon_panel.text).to include("Remove favicon")
        expect(favicon_panel.at_css("img")["src"]).to eq(Branding::Favicon.current.url)
      end
    end
  end
end
