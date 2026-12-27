class CreatePostAutosaves < ActiveRecord::Migration[8.1]
  # What an author typed in the post editor and did not save: see PostAutosave.
  #
  # One for each author and post. A post that is not created yet has no id, so
  # there it is one for each author and token. NULL is never equal to NULL in a
  # unique index, so each of the two counts only the rows that have its column.
  # Each also serves the foreign key it starts with.
  #
  # page_token names the page in the browser that wrote it last, so that an older
  # page, in another tab or on another device, does not write over it.
  def change
    create_table :post_autosaves do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :post, foreign_key: true, index: false
      t.string :token
      t.json :fields, null: false, default: {}
      t.datetime :based_on
      t.string :page_token

      t.timestamps

      t.index [ :post_id, :user_id ], unique: true
      t.index [ :user_id, :token ], unique: true
      t.check_constraint "(post_id IS NULL) <> (token IS NULL)", name: "post_autosaves_post_or_token"
    end
  end
end
