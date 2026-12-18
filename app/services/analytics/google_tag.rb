module Analytics
  # The Google Analytics 4 snippet, or nil when no measurement ID is set.
  #
  # The app owns the script and the site owner supplies only the ID. A box that
  # took a pasted snippet would be a way to run any script at all on the public
  # site.
  class GoogleTag
    def self.call = new(KantanPress::Config.google_analytics_id).call

    def initialize(measurement_id)
      @measurement_id = measurement_id
    end

    # Interpolated without escaping because KantanPress::Config returns only an
    # ID that matches GOOGLE_ANALYTICS_ID_FORMAT: "G-", capitals and digits.
    def call
      return if @measurement_id.blank?

      <<~HTML.html_safe
        <script async src="https://www.googletagmanager.com/gtag/js?id=#{@measurement_id}"></script>
        <script>
          window.dataLayer = window.dataLayer || [];
          function gtag(){dataLayer.push(arguments);}
          gtag('js', new Date());
          gtag('config', '#{@measurement_id}');
        </script>
      HTML
    end
  end
end
