module Admin
  class CommentsController < BaseController
    include Paging

    PER_PAGE = 20

    # Held comes first: those are the ones that wait for the admin. All is every
    # comment outside the Trash, as in WordPress.
    STATUSES = %w[held approved all trash].freeze

    # The Trash pages by thread, the other tabs by comment.
    def index
      @status = params[:status].to_s.presence_in(STATUSES) || STATUSES.first
      @counts = counts

      @status == "trash" ? load_trash : load_comments
      redirect_past_the_end
    end

    def update
      comment = Comment.find(params[:id])
      approved = params[:approved] == "true"

      if comment.trashed_at
        redirect_back fallback_location: admin_comments_path, alert: "That comment is in the Trash. Restore it first."
      else
        comment.update!(approved:)
        redirect_back fallback_location: admin_comments_path, notice: approved ? "Comment approved." : "Comment held."
      end
    end

    def trash
      count = Comments::Trash.call(Comment.find(params[:id]))

      if count.positive?
        redirect_back fallback_location: admin_comments_path, notice: "#{thread_label(count)} moved to Trash."
      else
        redirect_back fallback_location: admin_comments_path, alert: "That comment is already in the Trash."
      end
    end

    def restore
      comment = Comment.find(params[:id])

      if (count = Comments::Restore.call(comment))
        redirect_back fallback_location: trash_path, notice: "#{thread_label(count)} restored."
      elsif comment.trashed_at.nil?
        redirect_back fallback_location: trash_path, alert: "That comment is not in the Trash."
      else
        redirect_back fallback_location: trash_path, alert: "Restore the comment this one replies to."
      end
    end

    # Delete forever. Only from the Trash, so nothing goes for good in one step.
    def destroy
      if (count = Comments::DeleteForever.call(Comment.find(params[:id])))
        redirect_back fallback_location: trash_path, notice: "#{thread_label(count)} deleted forever."
      else
        redirect_back fallback_location: admin_comments_path, alert: "Move the comment to the Trash first."
      end
    end

    private
      def counts
        kept = Comment.kept.group(:approved).count
        approved, held = kept.fetch(true, 0), kept.fetch(false, 0)
        { held:, approved:, all: approved + held, trash: Comment.trashed.count }
      end

      def load_trash
        @page = requested_page
        result = Comments::TrashList.call(page: @page, per_page: PER_PAGE)
        @groups, @total_pages = result.groups, result.total_pages
      end

      def load_comments
        scope = { "held" => Comment.held, "approved" => Comment.approved, "all" => Comment.kept }.fetch(@status)
        @comments = rows_of_page(scope.includes(:post).order(published_at: :desc, id: :desc), PER_PAGE)
      end

      # The first tab has no name in its address: it is what the Comments link opens.
      def list_path(page)
        admin_comments_path(status: (@status unless @status == STATUSES.first), page: page_param(page))
      end

      def trash_path = admin_comments_path(status: "trash")

      # count is the comment and its replies together.
      def thread_label(count)
        replies = count - 1
        replies.zero? ? "Comment" : "Comment and #{helpers.pluralize(replies, "reply")}"
      end
  end
end
