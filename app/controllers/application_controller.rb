class ApplicationController < ActionController::Base
  include Authentication
  include ThemedRendering
  include CanonicalPath
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  around_action :use_site_time_zone

  private
    # Rails turns each time that it reads from the database, or from a form, into
    # this zone. So every date on a page follows the owner's choice, and no view
    # has to ask for it.
    def use_site_time_zone(&action) = Time.use_zone(KantanPress::Config.time_zone, &action)
end
