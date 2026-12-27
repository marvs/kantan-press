module Admin
  class PostsController < BaseController
    include PostParams
    include Paging

    PER_PAGE = 20
    DRAFTS_TO_CONTINUE = 3

    before_action :set_post, only: %i[edit update destroy publish unpublish]
    before_action :keep_notice_after_the_editor, only: :index

    def index
      @status = page_params[:status].presence_in(Post.statuses.keys)
      @query = page_params[:q].to_s.strip
      @counts = Post.group(:status).count

      # A draft has no date yet, so it stands where it was started.
      @posts = rows_of_page(listed_posts, PER_PAGE).includes(:categories, :featured_media_item)
      @comment_counts = Comment.where(post_id: @posts.map(&:id)).group(:post_id).count
      @drafts = first_view? ? Post.draft.order(updated_at: :desc, id: :desc).limit(DRAFTS_TO_CONTINUE) : Post.none

      redirect_past_the_end
    end

    def new
      @post = Post.new(status: :draft, post_type: :post)
    end

    def create
      @post = Post.new(author: Current.user)

      if save_form
        redirect_to edit_admin_post_path(@post), notice: "Post created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if save_form
        redirect_to edit_admin_post_path(@post), notice: "Post saved."
      else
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
    def publish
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

      # Turbo leaves the editor in two steps. It fetches the next page, finds that
      # the stylesheets differ, and then loads that page in full. Only the second
      # is seen, so "Post deleted." has to last until then.
      def keep_notice_after_the_editor
        from_editor = request.referer.to_s.match?(%r{/admin/posts/(?:new|\d+/edit)\b})
        flash.keep if from_editor && request.headers["X-Turbo-Request-Id"].present?
      end

      # The typed tags are not part of the post until they are saved, so the
      # form needs them back separately when it shows again.
      def save_form
        @typed_tags = post_params[:tag_names]

        Posts::Save.call(@post, post_params)
      end
  end
end
