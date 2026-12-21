class AddTrashedAtToComments < ActiveRecord::Migration[8.1]
  # When the admin moved the comment to the Trash. Nil means it is not in the
  # Trash. A separate column, not a third value of approved: Restore then puts
  # each comment back exactly as approved or held as it was.
  #
  # No index. The admin badge counts held comments on every admin page, but the
  # table holds a blog's comments, a few hundred rows, and SQLite scans that in
  # well under a millisecond.
  def change
    add_column :comments, :trashed_at, :datetime
  end
end
