require "rails_helper"

RSpec.describe KantanPress::Config do
  # rails_helper stubs these for every example so nothing reaches a real
  # bucket; this file is the one place their real behaviour is under test.
  before do
    %i[storage_backend media_base_url legacy_site_url turnstile_site_key turnstile_secret_key].each do |name|
      allow(described_class).to receive(name).and_call_original
    end
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:kantan_press, anything).and_return(nil)
    SiteSetting.reset_cache!
  end

  # Sets KANTAN_* variables for one example and puts the old values back, so
  # a developer's own .env cannot leak into the result either way.
  around do |example|
    saved = ENV.to_h.select { |name, _| name.start_with?("KANTAN_") }
    saved.each_key { |name| ENV.delete(name) }
    example.run
  ensure
    ENV.keys.select { |name| name.start_with?("KANTAN_") }.each { |name| ENV.delete(name) }
    ENV.update(saved)
  end

  def credentials(values)
    values.each do |name, value|
      allow(Rails.application.credentials).to receive(:dig).with(:kantan_press, name).and_return(value)
    end
  end

  def s3_env
    {
      "KANTAN_S3_ENDPOINT" => "https://s3.example.test",
      "KANTAN_S3_BUCKET" => "media",
      "KANTAN_S3_ACCESS_KEY_ID" => "AKIDEXAMPLE",
      "KANTAN_S3_SECRET_ACCESS_KEY" => "secret"
    }
  end

  describe ".setting (operator configuration)" do
    it "reads KANTAN_-prefixed ENV" do
      ENV["KANTAN_S3_BUCKET"] = "from-env"

      expect(described_class.setting(:s3_bucket)).to eq("from-env")
    end

    it "prefers ENV to credentials, so a deploy only needs secrets" do
      ENV["KANTAN_S3_BUCKET"] = "from-env"
      credentials(s3_bucket: "from-credentials")

      expect(described_class.setting(:s3_bucket)).to eq("from-env")
    end

    it "falls back to credentials when ENV is unset" do
      credentials(s3_bucket: "from-credentials")

      expect(described_class.setting(:s3_bucket)).to eq("from-credentials")
    end

    it "treats a blank ENV value as unset rather than as an empty setting" do
      ENV["KANTAN_S3_BUCKET"] = ""
      credentials(s3_bucket: "from-credentials")

      expect(described_class.setting(:s3_bucket)).to eq("from-credentials")
    end

    it "is nil when neither has it" do
      expect(described_class.setting(:s3_bucket)).to be_nil
    end
  end

  describe ".site_setting (site-owner configuration)" do
    # The opposite precedence to .setting: an admin form that silently lost
    # to a deploy-time variable would be worse than no form.
    it "prefers the admin's saved value to ENV" do
      ENV["KANTAN_SITE_TITLE"] = "From ENV"
      SiteSetting.set(:site_title, "From the admin")

      expect(described_class.site_title).to eq("From the admin")
    end

    it "falls back to ENV when nothing is saved" do
      ENV["KANTAN_SITE_TITLE"] = "From ENV"

      expect(described_class.site_title).to eq("From ENV")
    end

    it "defaults the title to Kantan Press" do
      expect(described_class.site_title).to eq("Kantan Press")
    end

    it "has no default description" do
      expect(described_class.site_description).to be_nil
    end
  end

  describe ".posts_per_page" do
    it "defaults to 10" do
      expect(described_class.posts_per_page).to eq(10)
    end

    it "uses a saved value inside the allowed range" do
      SiteSetting.set(:posts_per_page, "25")

      expect(described_class.posts_per_page).to eq(25)
    end

    it "accepts both ends of the range" do
      SiteSetting.set(:posts_per_page, "1")
      expect(described_class.posts_per_page).to eq(1)

      SiteSetting.set(:posts_per_page, "50")
      expect(described_class.posts_per_page).to eq(50)
    end

    # A page of 0 would divide by zero in pagination; a huge one would load
    # the whole archive in one request.
    it "falls back to the default for zero, too many, or garbage" do
      [ "0", "51", "-3", "lots" ].each do |value|
        SiteSetting.set(:posts_per_page, value)

        expect(described_class.posts_per_page).to eq(10), "#{value.inspect} was accepted"
      end
    end
  end

  describe ".time_zone" do
    it "is UTC until someone chooses one" do
      expect(described_class.time_zone.name).to eq("UTC")
    end

    it "prefers the admin's saved value to ENV" do
      ENV["KANTAN_TIME_ZONE"] = "Europe/London"
      SiteSetting.set(:time_zone, "Asia/Manila")

      expect(described_class.time_zone.name).to eq("Asia/Manila")
    end

    it "falls back to ENV when nothing is saved" do
      ENV["KANTAN_TIME_ZONE"] = "Europe/London"

      expect(described_class.time_zone.name).to eq("Europe/London")
    end

    # Every page needs a zone. ENV never goes through the form, and a name can be
    # gone from the next version of the server's time zone data.
    it "passes over a name that the server does not know" do
      ENV["KANTAN_TIME_ZONE"] = "Europe/London"

      [ "Asia/Nowhere", "UTC+8", "asia/manila", "../../etc/passwd" ].each do |name|
        SiteSetting.set(:time_zone, name)

        expect(described_class.time_zone.name).to eq("Europe/London"), "#{name.inspect} was accepted"
      end

      ENV["KANTAN_TIME_ZONE"] = "Manila"
      expect(described_class.time_zone.name).to eq("UTC")
    end
  end

  # What the form offers in place of a choice.
  describe ".default_time_zone" do
    it "is the server's own, whatever the admin chose" do
      SiteSetting.set(:time_zone, "Asia/Manila")
      expect(described_class.default_time_zone.name).to eq("UTC")

      ENV["KANTAN_TIME_ZONE"] = "Europe/London"
      expect(described_class.default_time_zone.name).to eq("Europe/London")
    end
  end

  describe ".google_analytics_id" do
    it "is nil until someone sets one, so nothing is tracked by default" do
      expect(described_class.google_analytics_id).to be_nil
    end

    it "prefers the admin's saved value to ENV" do
      ENV["KANTAN_GOOGLE_ANALYTICS_ID"] = "G-FROMENV123"
      SiteSetting.set(:google_analytics_id, "G-ADMIN12345")

      expect(described_class.google_analytics_id).to eq("G-ADMIN12345")
    end

    it "falls back to ENV when nothing is saved" do
      ENV["KANTAN_GOOGLE_ANALYTICS_ID"] = "G-FROMENV123"

      expect(described_class.google_analytics_id).to eq("G-FROMENV123")
    end

    # The value is written into a <script>, and one from ENV never passes
    # through the settings form, so the form cannot be the only check.
    it "ignores anything that is not a GA4 measurement ID" do
      [ "UA-12345-1", "GTM-ABC1234", "G-", "G-abc", "G-ABC123');alert(1);//", "G-ABC1234567\n</script>" ].each do |value|
        ENV["KANTAN_GOOGLE_ANALYTICS_ID"] = value

        expect(described_class.google_analytics_id).to be_nil, "#{value.inspect} was accepted"
      end
    end
  end

  describe ".turnstile_site_key and .turnstile_secret_key" do
    it "reads both from ENV" do
      ENV["KANTAN_TURNSTILE_SITE_KEY"] = "site-from-env"
      ENV["KANTAN_TURNSTILE_SECRET_KEY"] = "secret-from-env"

      expect(described_class.turnstile_site_key).to eq("site-from-env")
      expect(described_class.turnstile_secret_key).to eq("secret-from-env")
    end

    it "falls back to credentials" do
      credentials(turnstile_secret_key: "secret-from-credentials")

      expect(described_class.turnstile_secret_key).to eq("secret-from-credentials")
    end

    # Operator settings: a saved site setting with the same name must not be
    # able to supply the secret from the admin.
    it "ignores a site setting of the same name" do
      SiteSetting.set(:turnstile_secret_key, "from-the-admin")

      expect(described_class.turnstile_secret_key).to be_nil
    end
  end

  describe ".comments_open?" do
    it "is false with no Turnstile keys, so no post shows an unprotected form" do
      expect(described_class.comments_open?).to be(false)
    end

    it "is false with only one of the two keys" do
      ENV["KANTAN_TURNSTILE_SITE_KEY"] = "site"
      expect(described_class.comments_open?).to be(false)

      ENV.delete("KANTAN_TURNSTILE_SITE_KEY")
      ENV["KANTAN_TURNSTILE_SECRET_KEY"] = "secret"
      expect(described_class.comments_open?).to be(false)
    end

    it "is true with both keys" do
      ENV["KANTAN_TURNSTILE_SITE_KEY"] = "site"
      ENV["KANTAN_TURNSTILE_SECRET_KEY"] = "secret"

      expect(described_class.comments_open?).to be(true)
    end
  end

  describe ".publish_new_comments?" do
    it "is false by default, so a new comment is held for approval" do
      expect(described_class.publish_new_comments?).to be(false)
    end

    it "is true when the admin turned it on" do
      SiteSetting.set(:publish_new_comments, "1")

      expect(described_class.publish_new_comments?).to be(true)
    end

    it "is false when the admin turned it off, even if ENV turns it on" do
      ENV["KANTAN_PUBLISH_NEW_COMMENTS"] = "1"
      SiteSetting.set(:publish_new_comments, "0")

      expect(described_class.publish_new_comments?).to be(false)
    end

    it "falls back to ENV when nothing is saved" do
      ENV["KANTAN_PUBLISH_NEW_COMMENTS"] = "1"

      expect(described_class.publish_new_comments?).to be(true)
    end

    it "treats anything but \"1\" as off" do
      %w[true yes on 2].each do |value|
        SiteSetting.set(:publish_new_comments, value)

        expect(described_class.publish_new_comments?).to be(false), "#{value.inspect} was accepted"
      end
    end
  end

  describe ".storage_backend" do
    it "uses disk when nothing is configured, so development needs no setup" do
      expect(described_class.storage_backend).to eq(:disk)
    end

    it "switches to S3 once all four S3 values are present" do
      ENV.update(s3_env)

      expect(described_class.storage_backend).to eq(:s3)
    end

    it "stays on disk when any one S3 value is missing" do
      s3_env.each_key do |missing|
        ENV.update(s3_env.except(missing))
        ENV.delete(missing)

        expect(described_class.storage_backend).to eq(:disk), "chose S3 without #{missing}"
      end
    end

    it "honours an explicit choice over what is configured" do
      ENV.update(s3_env)
      ENV["KANTAN_STORAGE_BACKEND"] = "disk"

      expect(described_class.storage_backend).to eq(:disk)
    end
  end

  describe ".s3_config" do
    it "collects the S3 settings" do
      ENV.update(s3_env)
      ENV["KANTAN_S3_REGION"] = "sgp1"

      expect(described_class.s3_config).to eq(
        endpoint: "https://s3.example.test", bucket: "media", region: "sgp1",
        access_key_id: "AKIDEXAMPLE", secret_access_key: "secret"
      )
    end

    # Cloudflare R2 wants "auto"; Spaces and S3 accept it for signing too.
    it "defaults the region to auto" do
      expect(described_class.s3_config[:region]).to eq("auto")
    end
  end

  describe ".s3_config!" do
    it "returns the configuration when it is complete" do
      ENV.update(s3_env)

      expect(described_class.s3_config!).to include(bucket: "media")
    end

    it "names the variables to set when it is not" do
      ENV["KANTAN_S3_BUCKET"] = "media"

      expect { described_class.s3_config! }
        .to raise_error(described_class::Error, /KANTAN_S3_ENDPOINT.*KANTAN_S3_SECRET_ACCESS_KEY/m)
    end
  end

  describe ".media_base_url" do
    it "uses the configured CDN host" do
      ENV["KANTAN_MEDIA_BASE_URL"] = "https://cdn.example.test"

      expect(described_class.media_base_url).to eq("https://cdn.example.test")
    end

    it "defaults to /media on disk, which public/ serves directly" do
      expect(described_class.media_base_url).to eq("/media")
    end

    # On S3 there is no safe guess: the API endpoint is not publicly readable.
    # nil is what makes the import and storage_check refuse to run.
    it "has no default on S3" do
      ENV.update(s3_env)

      expect(described_class.media_base_url).to be_nil
    end
  end

  describe ".legacy_site_url" do
    it "reads the configured host" do
      credentials(legacy_site_url: "https://techandfi.com")

      expect(described_class.legacy_site_url).to eq("https://techandfi.com")
    end
  end
end
