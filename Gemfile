# Bundler skips versions published less than 3 days ago, so a compromised release
# has time to be noticed and pulled. For an urgent security fix, bypass it for
# that gem alone: bundle update --conservative --cooldown 0 <gem>
source "https://rubygems.org", cooldown: 3

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.3", ">= 8.1.3.1"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use sqlite3 as the database for Active Record
gem "sqlite3", ">= 2.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.7"

# Parses the WordPress WXR export during import [https://nokogiri.org]
gem "nokogiri"

# Uploads media to any S3-compatible object store (Cloudflare R2, S3, Spaces)
gem "aws-sdk-s3", "~> 1.248", require: false

# Renders themes. Liquid is a sandbox: a template cannot reach Ruby objects that
# were not handed to it as a drop, so a theme downloaded from a stranger cannot
# read the database, ENV, or the S3 credentials.
gem "liquid", "~> 5.14"

# Unpacks an uploaded theme .zip. 3.9 is the first release that enforces an
# entry's declared size on every read, not only on extract.
gem "rubyzip", "~> 3.9", require: "zip"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  gem "rspec-rails"
  gem "factory_bot_rails"
  gem "shoulda-matchers"

  # Stubs the HTTP calls the media importer makes when fetching WordPress uploads
  gem "webmock", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :development do
  # Loads .env so local runs get the KANTAN_* settings without exporting them.
  # Production takes its configuration from Kamal secrets instead.
  #
  # Deliberately not in :test — otherwise the suite inherits real credentials
  # and would push objects into the production bucket.
  gem "dotenv-rails"
end
