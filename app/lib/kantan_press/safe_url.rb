module KantanPress
  # The one check for a URL that came from someone else (an import, an
  # upload) before it goes into an href. Only http and https pass: a
  # javascript: or data: href runs script, or shows a page of its own, when a
  # reader clicks it.
  #
  # Returns the URL as it is, or nil. The caller escapes it like any other
  # text: link_to does, and a Liquid drop runs it through h.
  module SafeUrl
    SCHEMES = %w[http https].freeze

    module_function

    def call(url)
      return unless url.is_a?(String) && url.present?

      # URI.parse lowercases the scheme, and raises on a tab, a line break or a
      # leading space. A browser drops those, so "java\nscript:" would still be
      # javascript: to it.
      url if SCHEMES.include?(URI.parse(url).scheme)
    rescue URI::InvalidURIError
      nil
    end
  end
end
