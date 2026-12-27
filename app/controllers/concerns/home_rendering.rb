# Renders the home page: the newest posts, one page of them at a time.
#
# Shared by PostsController#index and by the preview on a theme's settings page,
# Admin::ThemePreviewsController.
module HomeRendering
  extend ActiveSupport::Concern
  include PostListing

  private
    def render_home
      list_posts(Post.live.type_post.newest_first) { |page| root_path(page: page) }

      render_themed("index", fallback: "posts/index",
                    page: Themes::Drops::PageDrop.new(
                      title: KantanPress::Config.site_title,
                      description: KantanPress::Config.site_description,
                      canonical_url: root_url(page: page_param)
                    ),
                    posts: post_drops(@posts),
                    pagination: @pagination)
    end
end
