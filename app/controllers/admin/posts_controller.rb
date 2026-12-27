module Admin
  class PostsController < BaseController
    include PostParams
    include Paging

    PER_PAGE = 20
    CARDS = 3

    before_action :set_post, only: %i[edit update destroy publish unpublish]
    before_action :set_autosave, only: %i[new create edit update publish]
    before_action :keep_notice_for_the_second_load, only: %i[index edit]
    # The Back button would show the editor as the browser stored it, without what
    # was typed since, and nothing on the page would say so.
    before_action :no_store, only: %i[new create edit update]

    def index
      @status = page_params[:status].presence_in(Post.statuses.keys)
      @query = page_params[:q].to_s.strip
      @counts = Post.group(:status).count

      # A draft has no date yet, so it stands where it was started.
      @posts = rows_of_page(listed_posts, PER_PAGE).includes(:categories, :featured_media_item)
      @comment_counts = Comment.where(post_id: @posts.map(&:id)).group(:post_id).count
      @unsaved = Current.user.post_autosaves.where(post_id: @posts.map(&:id)).pluck(:post_id)
      @unfinished = first_view? ? Posts::Unfinished.call(user: Current.user, limit: CARDS) : []

      redirect_past_the_end
    end

    def new
      @post = Post.new(status: :draft, post_type: :post)
      show_what_was_typed
    end

    def create
      @post = Post.new(author: Current.user)

      if save_form
        redirect_to edit_admin_post_path(@post), notice: "Post created."
      else
        keep_what_was_typed
        render :new, status: :unprocessable_content
      end
    end

    def edit = show_what_was_typed

    def update
      if save_form
        redirect_to edit_admin_post_path(@post), notice: "Post saved."
      else
        keep_what_was_typed
        render :edit, status: :unprocessable_content
      end
    end

    # Not redirect_back: from the editor, that is the page of the deleted post.
    # The list sends its own filter and page along instead.
    def destroy
      @post.destroy
      redirect_to admin_posts_path(page_params.compact_blank), notice: "Post deleted."
    end

    # A draft can have a date to come. Readers cannot open it until then.
    #
    # With unsaved changes, this would publish the older text, and the author
    # might not notice. The list has no button for it then, but a page that was
    # open before still does.
    def publish
      if @autosave
        return redirect_to edit_admin_post_path(@post),
                           alert: "“#{@post.title}” has unsaved changes. Save or discard them, then publish it."
      end

      @post.update(status: :published, published_at: @post.published_at || Time.current)

      notice = @post.scheduled? ? "Post scheduled for #{l(@post.published_at.to_date, format: :long)}." : "Post published."
      redirect_back fallback_location: admin_posts_path, notice: notice
    end

    def unpublish
      @post.update(status: :draft)
      redirect_back fallback_location: admin_posts_path, notice: "Post moved to drafts."
    end

    private
      def listed_posts
        posts = Post.order(Arel.sql("COALESCE(published_at, created_at) DESC"), id: :desc)
        posts = posts.where(status: @status) if @status
        posts = posts.title_contains(@query) if @query.present?
        posts
      end

      def first_view? = @status.nil? && @query.blank? && @page == 1

      def list_path(page) = admin_posts_path(status: @status, q: @query.presence, page: page_param(page))

      def set_post
        @post = Post.find(params[:id])
      end

      # What the author typed in this editor before, and did not save.
      def set_autosave
        @autosave_key = @post ? { post: @post } : { token: new_post_token }
        @autosaves = Current.user.post_autosaves.where(@autosave_key)
        @autosave = @autosaves.take
      end

      # A new post has no id to keep an autosave under. This stands for it, in the
      # form and in the address.
      def new_post_token = params[:autosave].to_s[PostAutosave::TOKEN] || PostAutosave.new_token

      def show_what_was_typed
        return unless @autosave

        @autosave.apply_to(@post)
        @typed_tags = @autosave.tag_names
      end

      # The page shows it again after a refused save, but only until someone
      # closes the tab.
      def keep_what_was_typed
        @autosave = Posts::Autosave.call(user: Current.user, **@autosave_key, attributes: post_params, based_on: params[:based_on], **sent_from)
      rescue Posts::Autosave::NewerExists
        # Nothing but the page has it then, and post_autosave.js has to know.
        @autosave = nil
        @unkept = true
      end

      # Turbo goes into the editor and out of it in two steps. It fetches the next
      # page, finds that the stylesheets differ, and then loads that page in full.
      # Only the second is seen, so "Post deleted." has to last until then.
      def keep_notice_for_the_second_load
        from_editor = request.referer.to_s.match?(%r{/admin/posts/(?:new|\d+/edit)\b})
        to_editor = action_name == "edit"
        flash.keep if from_editor != to_editor && request.headers["X-Turbo-Request-Id"].present?
      end

      # The typed tags are not part of the post until they are saved, so the
      # form needs them back separately when it shows again.
      def save_form
        @typed_tags = post_params[:tag_names]

        Posts::Save.call(@post, post_params, @autosaves.known_to(**sent_from))
      end
  end
end
