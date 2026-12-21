module Comments
  # Takes a trashed comment out of the Trash, with the replies that went into
  # the Trash in the same action. Returns how many it restored, or nil when it
  # refuses.
  #
  # Trash gives one action one trashed_at, so Restore walks down from the
  # comment through the replies with the comment's time. A reply the admin
  # trashed earlier, on its own, has an older time: it and its replies stay in
  # the Trash, as a thread of their own. The walk stops there, so no comment
  # comes back while the comment it answers stays in the Trash.
  #
  # It refuses a comment that is not in the Trash, and a reply whose parent is
  # still there: that reply would show on the site as a top-level comment, out
  # of its thread. The admin restores the thread from its first comment.
  class Restore
    def self.call(comment) = new(comment).call

    def initialize(comment)
      @comment = comment
    end

    # Asks the database, not the record: Trash writes with update_all, so a
    # record loaded before it does not know it is trashed.
    def call
      trashed_at = Comment.trashed.where(id: @comment.id).pick(:trashed_at)
      return unless trashed_at
      return if parent_trashed? && !parent_loop?

      ids = Subtree.call(@comment, within: Comment.where(trashed_at: trashed_at))
      Comment.where(id: ids).update_all(trashed_at: nil)
    end

    private
      def parent_trashed? = Comment.trashed.exists?(id: @comment.parent_id)

      # A parent below the comment is a parent loop from an import. Nothing in a
      # loop is a first comment, so each comment in it may be restored.
      def parent_loop? = Subtree.call(@comment).include?(@comment.parent_id)
  end
end
