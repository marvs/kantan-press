module Themes
  # The filters a theme template can call, on top of Liquid's own.
  #
  # URLs are built through the route helpers rather than string interpolation so
  # a theme cannot hardcode a permalink structure that the app later changes.
  module Filters
    def asset_url(path)
      bundle = @context.registers[:bundle]
      return "" if bundle.nil?

      version = bundle.asset_version(path)
      return "" if version.nil? # the theme does not ship this file

      "#{routes.theme_asset_path(slug: bundle.slug, path: path.to_s)}?v=#{version}"
    end

    def post_url(slug) = routes.post_path(slug.to_s)
    def category_url(slug) = routes.category_path(slug.to_s)
    def tag_url(slug) = routes.tag_path(slug.to_s)
    # Liquid always passes the piped value as the first argument, even to a
    # filter that has no use for it, so this must accept one.
    def feed_url(_input = nil) = routes.feed_path

    def archive_url(year, month)
      routes.archive_path(year: year, month: format("%02d", month.to_i))
    end

    def number_with_delimiter(number)
      ActiveSupport::NumberHelper.number_to_delimited(number)
    end

    # Liquid's own filter, with one difference: {{ "now" | date: "%Y" }} is the
    # time on the site. Liquid takes it from the clock of the server.
    def date(input, format)
      super(%w[now today].include?(input.to_s.downcase) ? Time.current : input, format)
    end

    private
      def routes = Rails.application.routes.url_helpers
  end
end
