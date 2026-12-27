# One page of posts at a time, for every list on the public site: the home page,
# the category, tag and month archives, and search.
module PostListing
  extend ActiveSupport::Concern

  private
    # Loads the page of scope that ?page= asks for. The block builds a page's
    # address from its number; it gets nil for page one, see #page_param.
    #
    # Sets @posts, @total_count and @pagination, which the theme and the ERB
    # views both read.
    def list_posts(scope, &page_path)
      per_page = KantanPress::Config.posts_per_page
      @total_count = scope.count
      total_pages = (@total_count / per_page.to_f).ceil
      # to_s, because a hand-made ?page[]=2 arrives as an array. A number past the
      # end gets the last page: after the owner raises the page size, old links
      # point at pages that are gone.
      @page = params[:page].to_s.to_i.clamp(1, [ total_pages, 1 ].max)
      @posts = scope.includes(:author, :categories, :featured_media_item)
                    .offset((@page - 1) * per_page).limit(per_page)
      @pagination = Themes::Drops::PaginationDrop.new(
        current_page: @page,
        total_pages: total_pages,
        path_builder: ->(page) { page_path.call(page_param(page)) }
      )
    end

    # A page number for a URL, or nil for page one. The route helpers leave a nil
    # parameter out, so page one keeps the list's own address and has only one.
    def page_param(page = @page)
      page if page > 1
    end
end
