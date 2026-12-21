class DecodeEntitiesInImportedCommentAuthorNames < ActiveRecord::Migration[8.1]
  # WordPress stores a commenter's name HTML-escaped ("Tom &amp; Jerry"). The
  # importer kept it so, and every page escapes the name again, so readers saw
  # "Tom &amp; Jerry". The importer now decodes the name, and this decodes the
  # names it already stored.
  #
  # Only imported rows: a reader's name from the comment form is stored as
  # typed. The decode is the one in KantanPress::DecodeEntities, copied here so
  # a later change to that module cannot change what this migration did.
  class MigrationComment < ActiveRecord::Base
    self.table_name = "comments"
  end

  # update_columns keeps callbacks and validations out of a data migration.
  def up
    MigrationComment.where.not(wp_comment_id: nil).where("author_name LIKE ?", "%&%;%").find_each do |comment|
      decoded = Nokogiri::HTML5.fragment(comment.author_name.gsub("<", "&lt;")).text
      comment.update_columns(author_name: decoded) unless decoded == comment.author_name
    end
  end

  # Nothing to put back: the escaped form only ever showed readers the codes.
  def down
  end
end
