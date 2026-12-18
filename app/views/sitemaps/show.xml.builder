xml.instruct!
# The *_url helpers build each address from the request, so the sitemap names
# whichever domain the site is served on.
xml.urlset(xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9") do
  xml.url { xml.loc root_url }

  @entries.each do |slug, updated_at|
    xml.url do
      xml.loc post_url(slug)
      # updated_at rather than published_at: lastmod tells a crawler a page is
      # worth fetching again, which an edit makes true. For an imported post
      # it is the import, which is when the page first existed at this address.
      xml.lastmod updated_at.utc.iso8601
    end
  end
end
