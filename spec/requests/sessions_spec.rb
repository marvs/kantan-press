require "rails_helper"

RSpec.describe "the sign-in page" do
  let(:user) { create(:user) }

  before { allow(KantanPress::Config).to receive(:site_title).and_return("The Stoic Engineer") }

  def page = Nokogiri::HTML5(response.body)

  def submit(email_address: user.email_address, password: AuthenticationHelpers::PASSWORD)
    post session_path, params: { email_address: email_address, password: password }
  end

  # This is what a site owner meets at /session/new, so it has to say whose site
  # this is rather than what software runs it.
  it "wears the site's own title, not the product name" do
    allow(KantanPress::Config).to receive(:site_title).and_return("Tea & <b>Code</b>")

    get new_session_path

    expect(page.at_css(".sign-in__name").text).to eq("Tea & <b>Code</b>")
    expect(page.title).to eq("Sign in · Tea & <b>Code</b>")
    expect(page.text).not_to include("Kantan Press")
  end

  it "has the tagline under the title, and no gap for one that is not set" do
    allow(KantanPress::Config).to receive(:site_description).and_return("Notes on code & servers")
    get new_session_path
    expect(page.at_css(".sign-in__tagline").text).to eq("Notes on code & servers")

    allow(KantanPress::Config).to receive(:site_description).and_return("")
    get new_session_path
    expect(page.css(".sign-in__tagline")).to be_empty
  end

  # It looks like the admin, but nobody is signed in: no section of the admin
  # shows, and no number of comments that wait. The site is the one way out.
  it "leads only to the site" do
    record = create(:post, categories: [ create(:category, name: "Stoicism") ])
    create(:comment, post: record, approved: false)

    get new_session_path

    expect(page.css("nav")).to be_empty
    expect(page.css("a").map { |link| [ link.text, link["href"] ] }).to eq([ [ "View site", root_path ] ])
  end

  describe "the favicon it links" do
    before { favicon_root }

    it "links the shipped default when nobody has uploaded one" do
      get new_session_path

      expect(response.body).to include('<link rel="icon" href="/icon.png" type="image/png">')
    end

    it "links the uploaded one instead when there is one" do
      install_favicon(extension: ".svg")

      get new_session_path

      expect(response.body).to match(%r{<link rel="icon" href="/favicon\?v=\d+" type="image/svg\+xml">})
      expect(response.body).not_to include("/icon.png")
    end
  end

  # A short address to type. It redirects rather than rendering the form, so the
  # sign-in page keeps one address.
  it "is reachable at /login" do
    get "/login"

    expect(response).to redirect_to(new_session_path)
  end

  # Where a refused sign-in leaves a browser that has no script: a reload of
  # that address is a GET.
  it "is reachable at the address its form goes to" do
    get session_path

    expect(response).to redirect_to(new_session_path)
  end

  it "names both fields, and starts at the first" do
    get new_session_path

    names = page.css("form .field").to_h { |field| [ field.at_css("label").text, field.at_css("input") ] }
    expect(names.keys).to eq([ "Email address", "Password" ])
    names.each_value { |input| expect(page.at_css("label[for=#{input['id']}]")).to be_present }
    expect(page.css("[autofocus]").map { |input| input["name"] }).to eq([ "email_address" ])
    expect(page.css(".flash")).to be_empty
  end

  # Password reset was removed: the mailer had no SMTP settings, no real from
  # address and a placeholder host, so the app promised an email it could not
  # send. A locked-out owner resets from the console instead.
  it "offers no password reset, because there is nothing behind it" do
    get new_session_path

    expect(response.body).not_to include("Forgot", "password reset")
    expect { passwords_path }.to raise_error(NameError)
  end

  describe "where a successful sign-in lands" do
    # Everyone with an account here is an admin — there is no reader role — so
    # the useful destination is the desk, not the front page.
    it "goes to the admin rather than the public home page" do
      submit

      expect(response).to redirect_to(admin_root_url)
    end

    # The default changes; being returned to the page you were actually after
    # does not.
    it "still returns to the page that sent you to the login" do
      %i[get head].each do |verb|
        public_send(verb, admin_media_items_path)
        expect(response).to redirect_to(new_session_path)

        submit

        expect(response).to redirect_to(admin_media_items_url), "after a #{verb}"
        delete session_path
      end
    end

    # Someone signed out in another tab and then pressed Publish. The address of
    # that button takes a PATCH and nothing else, so a browser that opens it
    # gets a page that does not exist.
    it "returns to the page a button was on, not to the address of the button" do
      patch publish_admin_post_path(create(:post)), headers: { "Referer" => admin_posts_url(status: "draft") }
      expect(response).to redirect_to(new_session_path)

      submit

      expect(response).to redirect_to(admin_posts_url(status: "draft"))
    end

    it "goes to the admin when the button did not say which page it was on" do
      patch publish_admin_post_path(create(:post))

      submit

      expect(response).to redirect_to(admin_root_url)
    end

    it "never goes to another site, whatever page the request says it is from" do
      patch publish_admin_post_path(create(:post)), headers: { "Referer" => "https://evil.example/sign-in" }

      submit

      expect(response).to redirect_to(admin_root_url)
    end
  end

  describe "a refused sign-in" do
    it "says so, keeps the email address, and goes to the password" do
      submit(email_address: "marvs@example.com", password: "wrong")

      expect(response).to have_http_status(:unprocessable_content)
      alert = page.at_css("[role=alert]")
      expect(alert.text.strip).to eq("That email address and password do not match. Try again.")
      expect(page.at_css("[name=email_address]")["value"]).to eq("marvs@example.com")

      # The alert is there when the page loads, so nothing announces it. The
      # field that gets the focus names it instead.
      password = page.at_css("[autofocus]")
      expect(password.to_h).to include("name" => "password", "aria-describedby" => alert["id"])
      expect(password["value"]).to be_nil
    end

    it "says the same for an address it does not know as for a wrong password" do
      submit(password: "wrong")
      known = page.at_css("[role=alert]").text

      submit(email_address: "nobody@example.com", password: "wrong")

      expect(page.at_css("[role=alert]").text).to eq(known)
    end

    it "shows what was typed as text" do
      submit(email_address: %("><script>alert(1)</script>), password: "wrong")

      expect(page.at_css("[name=email_address]")["value"]).to eq(%("><script>alert(1)</script>))
      expect(page.css("form script")).to be_empty
    end

    it "takes a hand-made request with a field missing, or with more than text in it" do
      [ {}, { email_address: user.email_address }, { password: "x" },
        { email_address: { a: "b" }, password: [ "x" ] } ].each do |params|
        post session_path, params: params

        expect(response).to have_http_status(:unprocessable_content), "#{params} gave #{response.status}"
      end
    end

    # The suite's cache counts nothing, so the count is stubbed.
    it "says how long to wait after too many tries" do
      allow(Rails.cache).to receive(:increment).and_return(11)

      submit
      expect(response).to redirect_to(new_session_path)
      follow_redirect!

      expect(page.at_css("[role=alert]").text.strip).to eq("Too many tries. Wait three minutes, then try again.")
      expect(page.css("[autofocus]").map { |input| input["name"] }).to eq([ "email_address" ])
    end
  end
end
