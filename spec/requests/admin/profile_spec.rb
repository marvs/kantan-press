require "rails_helper"

RSpec.describe "Admin::Profile" do
  it "keeps the profile page behind the login" do
    get admin_profile_path

    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    let!(:user) { sign_in(create(:user, email_address: "me@example.com")) }

    it "shows three forms, each saving on its own" do
      get admin_profile_path

      expect(response.body).to include(
        %(action="#{admin_profile_path}"),
        %(action="#{email_admin_profile_path}"),
        %(action="#{password_admin_profile_path}")
      )
    end

    def page = Nokogiri::HTML5(response.body)
    def form(path) = page.at_css("main form[action='#{path}']")

    # What the page says of a field: its error, or else its hint.
    def note(id)
      field = page.at_css("##{id}")
      page.at_css("##{field["aria-describedby"]}")&.text&.squish if field["aria-describedby"]
    end

    it "says what each form is for, and names its button after what it does" do
      get admin_profile_path

      forms = [ admin_profile_path, email_admin_profile_path, password_admin_profile_path ].map { |path| form(path) }
      expect(forms.map { |each| each.at_css("h2").text }).to eq([ "Display name", "Email address", "Password" ])
      expect(forms.map { |each| each.css("[type=submit]").map { |button| button["value"] } })
        .to eq([ [ "Save display name" ], [ "Change email address" ], [ "Change password" ] ])
    end

    # There is no reset link to find, so the page has to say so before the
    # password is lost.
    it "says what to do about a forgotten password" do
      get admin_profile_path

      expect(form(password_admin_profile_path).text.squish)
        .to include("Kantan Press sends no email, so there is no reset link.", "Rails console on the server")
    end

    # So a password manager offers the saved password in one field and
    # generates a new one in the others, instead of guessing.
    it "marks the password fields for a password manager" do
      get admin_profile_path

      expect(response.body).to include('autocomplete="current-password"', 'autocomplete="new-password"')
    end

    describe "the display name" do
      it "saves without asking for the current password" do
        patch admin_profile_path, params: { profile: { display_name: "Marvin Baltazar" } }

        expect(response).to redirect_to(admin_profile_path)
        expect(user.reload.display_name).to eq("Marvin Baltazar")
      end

      it "re-renders with the error and the typed name when it is too long" do
        patch admin_profile_path, params: { profile: { display_name: "a" * 101 } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(note("profile_display_name")).to eq("Display name is too long (maximum is 100 characters).")
        expect(page.at_css("#profile_display_name")["value"]).to eq("a" * 101)
        expect(user.reload.display_name).to be_nil
      end
    end

    describe "the email address" do
      it "changes it when the current password is right" do
        patch email_admin_profile_path,
              params: { email_change: { email_address: "new@example.com", current_password: AuthenticationHelpers::PASSWORD } }

        expect(response).to redirect_to(admin_profile_path)
        expect(user.reload.email_address).to eq("new@example.com")
      end

      it "refuses a wrong current password, keeping what was typed in the field" do
        patch email_admin_profile_path,
              params: { email_change: { email_address: "new@example.com", current_password: "wrong" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(note("email_change_current_password")).to eq("Current password is not correct.")
        expect(page.at_css("#email_change_email_address")["value"]).to eq("new@example.com")
        # Both forms have a current-password field; the error belongs only to
        # the one that was submitted.
        expect(response.body.scan("Current password is not correct").size).to eq(1)
        expect(user.reload.email_address).to eq("me@example.com")
      end

      # A hand-made POST can send a hash where a string belongs. It is dropped
      # rather than reaching the model as something to call #strip on.
      it "answers a malformed request with the form, not a 500" do
        patch email_admin_profile_path,
              params: { email_change: { email_address: { "x" => "y" }, current_password: AuthenticationHelpers::PASSWORD } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(user.reload.email_address).to eq("me@example.com")
      end
    end

    describe "the password" do
      def change_password(current: AuthenticationHelpers::PASSWORD, new: "a-brand-new-password", confirmation: new)
        patch password_admin_profile_path,
              params: { password_change: { current_password: current, password: new, password_confirmation: confirmation } }
      end

      it "changes it, signs out other sessions, and keeps this one signed in" do
        other = user.sessions.create!

        change_password

        expect(response).to redirect_to(admin_profile_path)
        expect(Session.exists?(other.id)).to be(false)
        expect(user.reload.authenticate("a-brand-new-password")).to be_truthy

        get admin_posts_path
        expect(response).to have_http_status(:ok)
      end

      it "refuses a wrong current password" do
        change_password(current: "wrong")

        expect(response).to have_http_status(:unprocessable_content)
        expect(note("password_change_current_password")).to eq("Current password is not correct.")
        expect(user.reload.authenticate(AuthenticationHelpers::PASSWORD)).to be_truthy
      end

      it "refuses a confirmation that does not match" do
        change_password(confirmation: "something-else")

        expect(response).to have_http_status(:unprocessable_content)
        expect(note("password_change_password_confirmation"))
          .to eq("The new passwords don't match. Type the same one in both fields.")
      end

      # The page is re-rendered on failure; it must never echo a password back.
      it "does not put any submitted password back into the page" do
        change_password(current: "wrong-guess-123", new: "new-secret-456")

        expect(response.body).not_to include("wrong-guess-123", "new-secret-456")
      end
    end

    # The test environment's cache is a null store, which never counts, so the
    # spec plays the part of a cache that has already seen ten attempts.
    describe "rate limiting" do
      before { allow(Rails.cache).to receive(:increment).and_return(11) }

      it "stops guessing the current password through either form" do
        patch email_admin_profile_path,
              params: { email_change: { email_address: "new@example.com", current_password: AuthenticationHelpers::PASSWORD } }
        expect(response).to redirect_to(admin_profile_path)
        expect(flash[:alert]).to eq("Too many attempts. Wait a few minutes, then try again.")

        patch password_admin_profile_path,
              params: { password_change: { current_password: AuthenticationHelpers::PASSWORD, password: "x", password_confirmation: "x" } }
        expect(flash[:alert]).to eq("Too many attempts. Wait a few minutes, then try again.")

        expect(user.reload.email_address).to eq("me@example.com")
        expect(user.authenticate(AuthenticationHelpers::PASSWORD)).to be_truthy
      end

      # Counted per account, not per IP address: a stolen session cookie used
      # from many addresses shares one count, and readers behind the same
      # Cloudflare edge do not share the owner's.
      it "counts attempts per account, not per IP address" do
        patch password_admin_profile_path,
              params: { password_change: { current_password: "wrong", password: "x", password_confirmation: "x" } }

        expect(Rails.cache).to have_received(:increment)
          .with("rate-limit:admin/profiles:#{user.id}", any_args)
      end

      it "leaves the display name alone, which asks for no password" do
        patch admin_profile_path, params: { profile: { display_name: "Marvin" } }

        expect(user.reload.display_name).to eq("Marvin")
      end
    end
  end
end
