module Admin
  class CommentsController < BaseController
    PER_PAGE = 50
    STATUSES = %w[approved held trash].freeze

    # All is every comment outside the Trash, as in WordPress. The Trash pages
    # by thread, the other filters by comment.
    def index
      @status = params[:status].to_s.presence_in(STATUSES)
      # to_s, so a hand-made page[]=2 reads as page 1 rather than raising.
      @page = [ params[:page].to_s.to_i, 1 ].max
      @counts = counts

      @status == "trash" ? load_trash : load_comments

      # Trashing the last comment of the last page returns the admin to a page
      # that is no longer there. Send them to the new last page.
      redirect_to page_path([ @total_pages, 1 ].max) if @page > [ @total_pages, 1 ].max
    end

    def update
      comment = Comment.find(params[:id])
      comment.update(approved: params[:approved] == "true")

      redirect_back fallback_location: admin_comments_path, notice: "Comment updated."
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
        { all: approved + held, approved:, held:, trash: Comment.trashed.count }
      end

      def load_trash
        result = Comments::TrashList.call(page: @page, per_page: PER_PAGE)
        @groups, @total_pages = result.groups, result.total_pages
      end

      def load_comments
        scope = { "approved" => Comment.approved, "held" => Comment.held }.fetch(@status, Comment.kept)
        @total_pages = (scope.count / PER_PAGE.to_f).ceil
        # The id breaks ties, so a comment cannot show on two pages or on none.
        @comments = scope.includes(:post).order(published_at: :desc, id: :desc)
          .offset((@page - 1) * PER_PAGE).limit(PER_PAGE)
      end

      def page_path(page) = admin_comments_path(status: @status, page: (page if page > 1))
      def trash_path = admin_comments_path(status: "trash")

      # count is the comment and its replies together.
      def thread_label(count)
        replies = count - 1
        replies.zero? ? "Comment" : "Comment and #{helpers.pluralize(replies, "reply")}"
      end
  end
end
