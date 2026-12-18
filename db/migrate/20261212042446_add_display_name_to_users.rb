class AddDisplayNameToUsers < ActiveRecord::Migration[8.1]
  # The name a post's byline shows. Nullable on purpose: blank means "fall back
  # to the part of the email before the @", which is what every post showed
  # before this column existed, so existing sites keep their bylines.
  def change
    add_column :users, :display_name, :string
  end
end
