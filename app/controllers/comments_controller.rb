# A reader's comment on a post. The form lives in comments/_form, and
# Comments::Create holds the rules.
#
# No rate_limit: it keys on request.remote_ip, and behind Cloudflare that is
# probably an edge server shared by unrelated readers. Turnstile is the guard,
# and a new comment is held for approval unless the owner says otherwise.
class CommentsController < ApplicationController
  include PostRendering

  allow_unauthenticated_access

  NOTICE_HELD = "Thanks. Your comment will appear after the author approves it.".freeze
  NOTICE_POSTED = "Thanks. Your comment is posted.".freeze

  def create
    post = Post.live.type_post.includes(:author, :categories, :tags).find_by(slug: params[:slug])

    # 404 while the Turnstile keys are missing, as well as for a page or a
    # draft: the form is not on the page then, so nothing honest posts here.
    raise ActiveRecord::RecordNotFound unless post && KantanPress::Config.comments_open?

    comment = Comments::Create.call(post: post, params: comment_params,
                                    turnstile_token: params["cf-turnstile-response"])

    if comment.persisted?
      # A flash key of its own: the form shows it, under any theme. The ERB
      # layout shows :notice, and the reader should see the message once.
      # The anchor is the new comment, or the banner when the comment is held:
      # #respond may have no box to scroll to (see comments/_form).
      redirect_to post_path(post.slug, anchor: comment.approved? ? "comment-#{comment.id}" : "comment-notice"),
                  flash: { comment_notice: comment.approved? ? NOTICE_POSTED : NOTICE_HELD }
    else
      render_post(post, comment: comment, parent: comment.parent, status: :unprocessable_content)
    end
  end

  private
    # A hand-made POST can send comment as a string, and permit would raise.
    def comment_params
      raw = params[:comment]
      raw.is_a?(ActionController::Parameters) ? raw.permit(:author_name, :content, :parent_id).to_h : {}
    end
end
