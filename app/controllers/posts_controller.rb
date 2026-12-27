class PostsController < ApplicationController
  include HomeRendering
  include PostRendering

  allow_unauthenticated_access

  def index
    # WordPress's /?p=123 permalinks land here; resolve them before rendering.
    if params[:p].present? && (post = Post.find_by(wp_post_id: params[:p]))
      return redirect_to post_path(post.slug), status: :moved_permanently
    end

    render_home
  end

  def show
    @post = Post.live.includes(:author, :categories, :tags).find_by(slug: params[:slug])

    if @post
      redirect_to_canonical_path(post_path(@post.slug))
      return if performed?

      return render_post(@post, parent: reply_parent(@post))
    end

    # An old permalink structure (date-based URLs, renamed slugs) resolves here.
    if (redirect = Redirect.lookup("/#{params[:slug]}"))
      return redirect_to redirect.to_path, status: redirect.status
    end

    raise ActiveRecord::RecordNotFound
  end

  def feed
    @posts = Post.live.type_post.newest_first.limit(20)

    respond_to do |format|
      format.atom
    end
  end
end
