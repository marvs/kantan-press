module Comments
  # Moves a comment and every reply below it to the admin's Trash. Returns how
  # many comments it moved.
  #
  # One trashed_at for the whole thread: Restore brings back the comments that
  # share it. approved stays as it was, so Restore puts each comment back
  # approved or held. A reply already in the Trash keeps its own time, so it
  # stays there when the thread comes back.
  #
  # at: lets the importer put a new reply in the Trash at its thread's time.
  #
  # update_all: Comment has no callbacks and no derived column. If it gets one,
  # this must save each row instead.
  class Trash
    def self.call(comment, at: Time.current) = Comment.where(id: Subtree.call(comment)).kept.update_all(trashed_at: at)
  end
end
