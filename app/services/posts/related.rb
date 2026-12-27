module Posts
  # The posts to read after this one: those that share the most categories and
  # tags with it, the nearest in date first.
  #
  # Nearest, not newest. An older post is often one part of a series, and the
  # parts on either side of it are the ones its reader wants next.
  #
  # What two posts share only sorts them. It never leaves one out, so a post in
  # an empty category still has something under it.
  class Related
    # An empty list of ids becomes IN (NULL), which matches no row.
    CLOSEST_FIRST = <<~SQL.squish.freeze
      (SELECT COUNT(*) FROM post_categories
        WHERE post_categories.post_id = posts.id AND post_categories.category_id IN (:category_ids))
      + (SELECT COUNT(*) FROM post_tags
        WHERE post_tags.post_id = posts.id AND post_tags.tag_id IN (:tag_ids)) DESC,
      ABS(JULIANDAY(posts.published_at) - JULIANDAY(:published_at)),
      posts.id DESC
    SQL

    def self.call(post, limit: 2) = new(post, limit).call

    def initialize(post, limit)
      @post = post
      @limit = limit
    end

    # None for a post that is not saved, which is what the editor's Preview
    # shows. The saved copy of the same post shares everything with it, so it
    # would come first.
    def call
      return Post.none if @post.new_record?

      Post.live.type_post.where.not(id: @post.id)
          .includes(:featured_media_item)
          .order(Arel.sql(CLOSEST_FIRST, category_ids: @post.category_ids, tag_ids: @post.tag_ids,
                                         published_at: @post.published_at.utc.to_fs(:db)))
          .limit(@limit)
    end
  end
end
