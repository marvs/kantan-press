module Comments
  # The ids of a comment and every reply below it, at any depth, held and
  # trashed ones included: the comment first, then each level down.
  #
  # Trash and Delete forever act on a whole thread, so a reply never shows on
  # the site while the comment it answers is in the Trash.
  #
  # within: limits the walk to the replies in that relation. A reply outside it
  # stops the walk, so nothing below it is collected either. Restore walks
  # within one trashed_at this way.
  class Subtree
    def self.call(comment, within: Comment.all) = new(comment, within).call

    def initialize(comment, within)
      @comment = comment
      @within = within
    end

    # One query per level. A seen set, because imported rows are not checked
    # against each other and parents can form a loop.
    def call
      ids = [ @comment.id ]
      seen = ids.to_set
      level = ids

      while level.any?
        level = @within.where(parent_id: level).pluck(:id).select { |id| seen.add?(id) }
        ids.concat(level)
      end

      ids
    end
  end
end
