# Answers each public page at one path. A request that reached the page by
# another one — no trailing slash, a one-digit month, a doubled slash — gets a
# 301 to the canonical path. A search engine then sees one URL per page instead
# of two that it has to reconcile through rel=canonical, which is slower to
# settle, and slower still in the middle of a domain move.
module CanonicalPath
  extend ActiveSupport::Concern

  private
    # Call it after the record is found, with the record's path from a route
    # helper, then `return if performed?`. Calling it before the lookup would
    # add a hop in front of every 404 and every imported Redirect.
    #
    # Compared against original_fullpath, not request.path: the router
    # normalizes PATH_INFO before dispatch and strips the trailing slash, so
    # request.path never has one. Rails records the path as the client sent it
    # before routing.
    #
    # The target comes from the route helper, never from the request. A
    # request for "//example.com" routes to the same action, and redirecting to
    # its own path would send the reader to another site.
    def redirect_to_canonical_path(path)
      requested, query = request.original_fullpath.split("?", 2)
      return if requested == path

      redirect_to query.present? ? "#{path}?#{query}" : path, status: :moved_permanently
    end
end
