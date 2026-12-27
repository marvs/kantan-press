# Renders the public site through the active theme, with the app's own ERB
# views as the safety net.
#
# A theme is third-party code, so a broken one must not be able to take the
# public site down. In development and test a theme error is raised so it is
# impossible to miss; in production it is logged and the matching ERB view is
# rendered instead, which is exactly what the site did before themes existed.
module ThemedRendering
  extend ActiveSupport::Concern

  private
    # head_html is markup the app adds before </head> for this page alone, such
    # as a post's structured data. See #with_head_tags.
    def render_themed(template, fallback:, status: :ok, head_html: nil, **assigns)
      selection = theme_selection
      return render(fallback, status: status) if selection.nil?

      html = Themes::Renderer.call(
        bundle: selection.bundle,
        template: template,
        settings: selection.settings,
        assigns: theme_assigns(assigns)
      )

      render html: with_head_tags(html, head_html).html_safe, layout: false, status: status
    rescue Liquid::Error, Themes::Bundle::MissingTemplate => e
      theme_failed(e, template: template, slug: selection.bundle.slug, fallback: fallback, status: status)
    end

    # The theme to render with, and its settings. The preview on a theme's
    # settings page has its own answer: Admin::ThemePreviewsController.
    def theme_selection = Theme.selection

    def theme_failed(error, template:, slug:, fallback:, status:)
      raise error unless Rails.env.production?

      Rails.logger.error("Theme #{slug} failed to render #{template}: #{error.class}: #{error.message}")
      render fallback, status: status
    end

    # Put in by the app rather than offered to themes as fields: the analytics
    # tag on every page, and whatever the action passed as head_html. A theme
    # that did not print a field would stop the counting, or hide the post from
    # article results, and nothing on the page would show it.
    #
    # sub rather than gsub: a post can quote a </head> of its own further down.
    def with_head_tags(html, head_html)
      tags = [ head_html, helpers.google_analytics_tag ].compact
      return html if tags.empty?

      html.sub(%r{</head\s*>}i) { |closing| "#{tags.join}#{closing}" }
    end

    def theme_assigns(assigns)
      assigns.transform_keys(&:to_s).merge("site" => Themes::Drops::SiteDrop.new)
    end

    def post_drops(posts)
      posts.map { |post| Themes::Drops::PostDrop.new(post) }
    end
end
