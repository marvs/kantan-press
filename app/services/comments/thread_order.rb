module Comments
  # Puts the shown comments of one post in thread order: each top-level
  # comment, oldest first, followed by its replies, depth first. Without this
  # the comments listed by date, and a reply sat under whichever comment came
  # just before it in time.
  #
  # reply is true for an entry that shows under its parent. A theme indents it.
  # A reply whose parent is not in the list (held or deleted) shows as a
  # top-level comment, not as a reply to nothing.
  #
  # Not called Thread: inside this namespace that name would shadow Ruby's.
  class ThreadOrder
    Entry = Data.define(:comment, :reply)

    def self.call(comments) = new(comments).call

    def initialize(comments)
      @comments = comments.to_a
    end

    def call
      ids = @comments.to_set(&:id)
      replies = @comments.select { |comment| ids.include?(comment.parent_id) }.group_by(&:parent_id)
      roots = @comments.reject { |comment| ids.include?(comment.parent_id) }

      entries = []
      seen = Set.new
      by_time(roots).each { |root| walk(root, false, replies, entries, seen) }

      # Imported rows are not checked against each other, so parents can form
      # a loop that no top-level comment reaches. List those rather than lose
      # them.
      by_time(@comments.reject { |comment| seen.include?(comment.id) }).each do |comment|
        walk(comment, false, replies, entries, seen)
      end

      entries
    end

    private
      def walk(comment, reply, replies, entries, seen)
        return unless seen.add?(comment.id)

        entries << Entry.new(comment:, reply:)
        by_time(replies.fetch(comment.id, [])).each { |child| walk(child, true, replies, entries, seen) }
      end

      # to_f, so an imported comment with no publish time sorts first rather
      # than raising on a comparison with nil. The id breaks ties.
      def by_time(comments) = comments.sort_by { |comment| [ comment.published_at.to_f, comment.id ] }
  end
end
