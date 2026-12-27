class CategoriesController < ApplicationController
  include PostListing

  allow_unauthenticated_access

  def show
    @category = Category.find_by!(slug: params[:slug])
    redirect_to_canonical_path(category_path(@category.slug))
    return if performed?

    list_posts(@category.posts.live.newest_first) { |page| category_path(@category.slug, page: page) }

    render_themed("archive", fallback: :show,
                  page: Themes::Drops::PageDrop.new(title: @category.name,
                                                    description: @category.description,
                                                    canonical_url: category_url(@category.slug, page: page_param)),
                  posts: post_drops(@posts),
                  pagination: @pagination,
                  archive: Themes::Drops::ArchiveDrop.new(title: @category.name, kind: "category",
                                                          description: @category.description,
                                                          total_count: @total_count),
                  category: Themes::Drops::CategoryDrop.new(@category))
  end
end
