module Admin
  class SettingsController < BaseController
    # The allow-list. Anything not named here cannot be written from the form,
    # so a submitted "s3_secret_access_key" is dropped rather than stored.
    FIELDS = %w[site_title site_description time_zone posts_per_page google_analytics_id publish_new_comments].freeze

    def show
      @settings = SiteSetting.to_h
      @errors = {}
      @favicon = Branding::Favicon.current
    end

    def update
      @settings = submitted
      @errors = validate(@settings)

      if @errors.any?
        @favicon = Branding::Favicon.current
        return render(:show, status: :unprocessable_content)
      end

      @settings.each { |key, value| SiteSetting.set(key, value) }
      redirect_to admin_settings_path, notice: "Settings saved."
    end

    private
      def submitted
        # to_s because permit lets an uploaded file through as a scalar, and
        # everything below treats these as strings.
        settings = params.fetch(:settings, ActionController::Parameters.new)
                         .permit(*FIELDS).to_h.transform_values(&:to_s)

        # Pasted from the Google Analytics screen, so it often brings a space.
        if settings.key?("google_analytics_id")
          settings["google_analytics_id"] = settings["google_analytics_id"].strip
        end

        # A checkbox: "1" when ticked, the hidden "0" when not. Stored as "0"
        # rather than cleared, so turning it off wins over the ENV value.
        if settings.key?("publish_new_comments")
          settings["publish_new_comments"] = settings["publish_new_comments"] == "1" ? "1" : "0"
        end

        settings
      end

      def validate(settings)
        errors = {}
        time_zone = settings["time_zone"]

        if time_zone.present? && KantanPress::TimeZones.names.exclude?(time_zone)
          errors["time_zone"] = "Time zone must be one from the list"
        end

        per_page = settings["posts_per_page"]

        if per_page.present? && !valid_per_page?(per_page)
          errors["posts_per_page"] = "Posts per page must be a whole number between 1 and 50"
        end

        analytics_id = settings["google_analytics_id"]

        if analytics_id.present? && !analytics_id.match?(KantanPress::Config::GOOGLE_ANALYTICS_ID_FORMAT)
          errors["google_analytics_id"] = "Google Analytics ID must look like G-XXXXXXXXXX"
        end

        errors
      end

      def valid_per_page?(value)
        value.match?(/\A\d+\z/) && KantanPress::Config::POSTS_PER_PAGE_RANGE.cover?(value.to_i)
      end
  end
end
