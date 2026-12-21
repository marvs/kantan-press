# Renders one post or page with its comments and, on a post, the comment form.
#
# Shared because two actions show a post: PostsController#show, and
# CommentsController#create when a comment is refused and the post shows again
# with the form filled in and the errors above it.
module PostRendering
  extend ActiveSupport::Concern

  private
    # comment is what the reader typed (a new Comment when there is nothing yet).
    # parent is the comment being answered, or nil.
    def render_post(post, comment: Comment.new, parent: nil, status: :ok)
      @post = post
      @comment_form_html = comment_form_html(post, comment, parent)

      # "posts/show" rather than :show, which in CommentsController would look
      # for comments/show.
      render_themed(post.type_page? ? "page" : "post", fallback: "posts/show", status: status,
                    head_html: helpers.article_structured_data_tag(post),
                    page: post_page_drop(post),
                    post: Themes::Drops::PostDrop.new(post, comment_form_html: @comment_form_html))
    end

    # Rendered here, not in the theme, so the CSRF token, the field names and
    # the Turnstile widget are right under any theme. Nil on a page and while
    # the Turnstile keys are missing: no form is better than an unprotected one.
    def comment_form_html(post, comment, parent)
      return unless post.type_post? && KantanPress::Config.comments_open?

      render_to_string(partial: "comments/form", formats: [ :html ],
                       locals: { post: post, comment: comment, parent: parent, reply_names: reply_names(post) })
    end

    # Shown comment id => name, for the dialog's "Reply to Ana" title. A Reply
    # link can point at any of them. pluck: the theme loads the comments
    # through its own query, and this needs two columns.
    def reply_names(post)
      post.approved_comments.pluck(:id, :author_name).to_h { |id, name| [ id, name.presence || "Anonymous" ] }
    end

    # The comment a Reply link chose, from ?replytocom=. Only a shown comment on
    # this post: anything else opens the ordinary form.
    def reply_parent(post)
      id = params[:replytocom]
      return unless id.is_a?(String) && id.match?(/\A\d+\z/)

      post.comments.approved.find_by(id: id)
    end

    # The head metadata the ERB view used to set with content_for, moved here so
    # it does not depend on a theme author remembering the og: tags.
    def post_page_drop(post)
      Themes::Drops::PageDrop.new(
        title: post.title,
        description: helpers.excerpt_plain_text(post, length: 160),
        canonical_url: post_url(post.slug),
        image_url: (post.featured_media_item.url if post.featured_media_item&.stored?),
        kind: "article",
        published_time: post.published_at&.utc&.iso8601
      )
    end
end
