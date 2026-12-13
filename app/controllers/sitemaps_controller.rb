# The sitemap search engines read to find every page without crawling for it.
# After a domain move it is how the new addresses are discovered quickly.
#
# Lists the home page and every live post and page. Category, tag and month
# archives are left out: they are lists of the same posts, which a crawler
# reaches through the links on every page anyway.
class SitemapsController < ApplicationController
  allow_unauthenticated_access

  # The sitemap protocol's limit for one file, home page included. A blog
  # that outgrows it needs a sitemap index, not a longer file.
  MAX_URLS = 50_000

  def show
    # pluck rather than loading posts: content is the bulk of every row, and
    # the sitemap needs none of it.
    @entries = Post.live.newest_first.limit(MAX_URLS - 1).pluck(:slug, :updated_at)
  end
end
