module Admin
  # Where post_autosave.js sends what an author types in the post editor, and
  # where the editor's Discard button goes.
  class PostAutosavesController < BaseController
    include PostParams

    before_action :set_autosaves

    def update
      autosave = Posts::Autosave.call(user: Current.user, **@key, attributes: post_params, based_on: params[:based_on], **sent_from)

      render json: { kept: autosave.present? }
    rescue Posts::Autosave::NewerExists
      head :conflict
    end

    # The script comes here too, once the author has taken everything back. A
    # newer one, from another page, stays.
    def destroy
      @autosaves.known_to(**sent_from).delete_all

      respond_to do |format|
        format.html { redirect_after_discard }
        format.json { head :no_content }
      end
    end

    private
      # What the autosave is for: a post, or the token of one not created yet.
      # There is one at most, or none.
      def set_autosaves
        @key = params[:post_id].present? ? { post: Post.find(params[:post_id]) } : { token: params.expect(:token) }
        @autosaves = Current.user.post_autosaves.where(@key)
      end

      def redirect_after_discard
        post = @key[:post]

        if @autosaves.exists?
          redirect_to post ? edit_admin_post_path(post) : new_admin_post_path(autosave: @key[:token]),
                      alert: "There are newer unsaved changes, from another tab or device."
        elsif post
          redirect_to edit_admin_post_path(post), notice: "Changes discarded."
        else
          redirect_to admin_posts_path, notice: "Post discarded."
        end
      end
  end
end
