class SearchesController < ApplicationController
  include PostListing

  allow_unauthenticated_access

  def show
    @query = params[:q].to_s.strip
    list_posts(Posts::Search.call(@query)) { |page| search_path(q: @query, page: page) }

    render_themed("search", fallback: :show,
                  page: Themes::Drops::PageDrop.new(title: heading, canonical_url: canonical_url,
                                                    robots: "noindex, follow"),
                  posts: post_drops(@posts),
                  pagination: @pagination,
                  search: Themes::Drops::SearchDrop.new(query: @query, total_count: @total_count),
                  archive: Themes::Drops::ArchiveDrop.new(title: heading, kind: "search", total_count: @total_count))
  end

  private
    def heading
      @query.present? ? "Search results for \"#{@query}\"" : "Search"
    end

    def canonical_url
      @query.present? ? search_url(q: @query) : search_url
    end
end
