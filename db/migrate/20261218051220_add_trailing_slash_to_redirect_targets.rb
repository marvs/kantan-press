class AddTrailingSlashToRedirectTargets < ActiveRecord::Migration[8.1]
  # Post URLs now end with a slash, the WordPress form, and the slash-less form
  # is a 301 to it. The importer wrote each redirect's target as "/slug", so an
  # old date-based permalink would take two hops to reach its post. The
  # importer now writes "/slug/", and this brings the rows it already wrote in
  # line.
  #
  # Only a single path segment changes, because that is all the importer ever
  # wrote. A target of any other shape is left alone.
  class MigrationRedirect < ActiveRecord::Base
    self.table_name = "redirects"
  end

  WITHOUT_SLASH = %r{\A/[^/?#]+\z}
  WITH_SLASH = %r{\A/[^/?#]+/\z}

  # update_columns keeps callbacks and validations out of a data migration, and
  # the local model class keeps this migration working even if Redirect changes
  # later.
  def up
    MigrationRedirect.find_each do |redirect|
      next unless redirect.to_path.match?(WITHOUT_SLASH)

      redirect.update_columns(to_path: "#{redirect.to_path}/")
    end
  end

  def down
    MigrationRedirect.find_each do |redirect|
      next unless redirect.to_path.match?(WITH_SLASH)

      redirect.update_columns(to_path: redirect.to_path.delete_suffix("/"))
    end
  end
end
