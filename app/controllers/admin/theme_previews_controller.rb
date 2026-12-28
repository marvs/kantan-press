module Admin
  # The site in one theme, with the settings as they stand in the form on the
  # theme's settings page, saved or not. That page shows this one in a frame.
  #
  # The theme does not have to be the active one, and a theme from a zip is
  # untrusted: its script must not run on this origin, with the admin's session.
  # The policy below sees to that, in the frame and in a tab. allow-same-origin
  # is safe where no script runs. The fonts do not load without it, and the
  # settings page could not keep the preview's place.
  class ThemePreviewsController < BaseController
    include HomeRendering
    include PostRendering

    POLICY = "sandbox allow-same-origin; frame-ancestors 'self'".freeze

    before_action { response.headers["Content-Security-Policy"] = POLICY }
    before_action :load_theme

    def show
      post = sample_post if params[:view] == "post"

      post ? render_post(post) : render_home
    end

    private
      # The frame loads while the author can already press "Save settings".
      def beside_the_page? = true

      def load_theme
        @theme = Theme.find_or_initialize_by(slug: params[:theme_slug].to_s)

        raise ActiveRecord::RecordNotFound if @theme.bundle.nil?
      end

      def theme_selection
        Theme::Selection.new(bundle: @theme.bundle, settings: @theme.settings_with(form_values), theme: @theme)
      end

      def form_values = params.permit(settings: @theme.bundle.settings_schema.map(&:key))[:settings].to_h

      # With a cover image if there is one, because a setting can be about that.
      def sample_post
        posts = Post.live.type_post.newest_first

        posts.joins(:featured_media_item).merge(MediaItem.stored).first || posts.first
      end

      # A reader would get the app's own plain page. The admin gets the reason.
      def theme_failed(error, **)
        render plain: "This theme cannot show this page. #{error.message}", status: :unprocessable_content
      end

      # A link would open its page in the frame, in the preview's place. This
      # sends it to a new tab instead, and the sandbox opens none.
      def with_head_tags(html, head_html) = super(html, %(#{head_html}<base target="_blank">))
  end
end
