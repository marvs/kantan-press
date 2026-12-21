module Comments
  # Deletes a trashed comment and every reply below it. Returns how many it
  # deleted, or nil when the comment is not in the Trash: nothing is deleted
  # for good in one step.
  #
  # One delete_all, not destroy. SQLite checks the parent_id foreign key at the
  # end of the statement, when the whole thread is gone, and dependent:
  # :destroy would recurse forever on an imported parent loop. Comment has no
  # callbacks to skip.
  class DeleteForever
    # Asks the database, not the record: Trash writes with update_all, so a
    # record loaded before it does not know it is trashed.
    def self.call(comment)
      return unless Comment.trashed.exists?(comment.id)

      Comment.where(id: Subtree.call(comment)).delete_all
    end
  end
end
