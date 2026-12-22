module Admin
  class PostsController < BaseController
    include PostParams

    before_action :set_post, only: %i[edit update destroy publish unpublish]

    def index
      @posts = Post.includes(:categories, :tags)
                   .order(Arel.sql("COALESCE(published_at, created_at) DESC"))
      @posts = @posts.where(status: params[:status]) if Post.statuses.key?(params[:status])
      @posts = @posts.where("title LIKE ?", "%#{params[:q]}%") if params[:q].present?
      @counts = Post.group(:status).count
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

    def destroy
      @post.destroy
      redirect_to admin_posts_path, notice: "Post deleted."
    end

    def publish
      @post.update(status: :published, published_at: @post.published_at || Time.current)
      redirect_back fallback_location: admin_posts_path, notice: "Post published."
    end

    def unpublish
      @post.update(status: :draft)
      redirect_back fallback_location: admin_posts_path, notice: "Post moved to drafts."
    end

    private
      def set_post
        @post = Post.find(params[:id])
      end

      # The typed tags are not part of the post until they are saved, so the
      # form needs them back separately when it shows again.
      def save_form
        @typed_tags = post_params[:new_tag_names]

        Posts::Save.call(@post, post_params)
      end
  end
end
