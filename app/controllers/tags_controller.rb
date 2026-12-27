class TagsController < ApplicationController
  include PostListing

  allow_unauthenticated_access

  def show
    @tag = Tag.find_by!(slug: params[:slug])
    redirect_to_canonical_path(tag_path(@tag.slug))
    return if performed?

    list_posts(@tag.posts.live.newest_first) { |page| tag_path(@tag.slug, page: page) }

    render_themed("archive", fallback: :show,
                  page: Themes::Drops::PageDrop.new(title: @tag.name,
                                                    canonical_url: tag_url(@tag.slug, page: page_param)),
                  posts: post_drops(@posts),
                  pagination: @pagination,
                  archive: Themes::Drops::ArchiveDrop.new(title: @tag.name, kind: "tag", total_count: @total_count),
                  tag: Themes::Drops::TagDrop.new(@tag))
  end
end
