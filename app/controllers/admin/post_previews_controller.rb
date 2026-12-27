module Admin
  # The Preview button in the post editor. It posts the whole form here, into a
  # tab of its own, and gets back the page a reader would see. Nothing is saved.
  #
  # The response is the request's own HTML, unescaped, on this site's origin.
  # That is only safe because the request has to come from the admin's own form:
  # never skip the sign-in or the forgery check here, and never render from a
  # GET, or a link on another site could run a script as the admin.
  class PostPreviewsController < BaseController
    include PostParams
    include PostRendering

    # For the ERB views, which show when a theme fails. A theme brings its own.
    layout "application"

    # Someone went into the address bar of the preview and pressed Enter. There
    # is nothing to show without the form.
    def show = redirect_to(admin_posts_path)

    def create
      saved_post = Post.find(params[:post_id]) if params[:post_id].present?

      render_preview Posts::BuildPreview.call(attributes: post_params, author: Current.user, saved_post: saved_post)
    end

    private
      # Not the page with the button, as elsewhere: that is the editor, still
      # open in its own tab.
      def address_to_return_to = admin_posts_url
  end
end
