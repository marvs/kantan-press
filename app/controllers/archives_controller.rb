class ArchivesController < ApplicationController
  include PostListing

  allow_unauthenticated_access

  # Serves WordPress's /YYYY/MM/ sidebar archive links.
  def show
    @year = params[:year].to_i
    @month = params[:month].to_i
    raise ActiveRecord::RecordNotFound unless @month.between?(1, 12)

    redirect_to_canonical_path(archive_path(archive_params))
    return if performed?

    list_posts(Post.live.type_post.in_month(@year, @month).newest_first) do |page|
      archive_path(archive_params.merge(page: page))
    end

    render_themed("archive", fallback: :show,
                  page: Themes::Drops::PageDrop.new(title: "#{Date::MONTHNAMES[@month]} #{@year}",
                                                    canonical_url: archive_url(archive_params.merge(page: page_param))),
                  posts: post_drops(@posts),
                  pagination: @pagination,
                  archive: Themes::Drops::ArchiveDrop.new(title: "#{Date::MONTHNAMES[@month]} #{@year}",
                                                          kind: "month", year: @year, month: @month,
                                                          total_count: @total_count))
  end

  private
    # Zero-padded, as WordPress wrote them: /2016/1/ is the same archive as
    # /2016/01/, and only the second is canonical.
    def archive_params = { year: format("%04d", @year), month: format("%02d", @month) }
end
