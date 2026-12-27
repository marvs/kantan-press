module Posts
  # The post as the editor's form has it now, for the Preview button. Nothing is
  # saved, not even when the post exists already.
  #
  # Always a new Post, never the saved one with the form's values assigned: on a
  # saved record, category_ids= and tags= write to the database at once, so a
  # preview of a live post would change it for readers.
  class BuildPreview
    # What the saved post supplies when the form did not send a field. The form
    # leaves a field out rather than sending it blank in one case that matters:
    # the image picker lists the 300 newest images, so an older featured image
    # has no radio button to be checked. A save leaves it alone, so this does.
    FROM_SAVED_POST = %w[title slug content excerpt status post_type published_at featured_media_item_id].freeze

    # attributes is the form's post hash. saved_post is the post being edited,
    # or nil on the new-post page.
    def self.call(attributes:, author:, saved_post: nil) = new(attributes, author, saved_post).call

    def initialize(attributes, author, saved_post)
      @attributes = attributes.to_h.with_indifferent_access
      @author = author
      @saved_post = saved_post
    end

    def call
      post = Post.new(columns)
      post.author = @saved_post ? @saved_post.author : @author
      post.title = "Untitled" if post.title.blank?
      post.slug = usable_slug(post)
      post.published_at ||= Time.current
      post.updated_at = Time.current
      post.categories = Category.where(id: category_ids)
      post.tags = tags
      post.featured_media_item = picked_image || post.featured_media_item
      post.tap(&:readonly!)
    end

    private
      def columns
        saved = @saved_post ? @saved_post.attributes.slice(*FROM_SAVED_POST) : {}

        saved.merge(@attributes.slice(*FROM_SAVED_POST))
      end

      # Every link to the post is built from its slug, and post_path raises
      # without a valid one. The author is still typing, so neither the slug nor
      # the title has to be ready.
      def usable_slug(post)
        [ post.slug, post.title.parameterize ].find { |slug| slug.to_s.match?(Sluggable::FORMAT) } || "preview"
      end

      def category_ids = @attributes.fetch(:category_ids) { current.category_ids }

      # Without the names a save would refuse: they have no slug to link to.
      def tags
        return current.tags.to_a unless @attributes.key?(:tag_names)

        current.tags_named(@attributes[:tag_names]).select { |tag| tag.slug.present? }
      end

      # The post whose terms count when the form did not send them.
      def current = @saved_post || Post.new

      # Nil for a file a save would refuse. The save is where the author reads
      # why; a preview that failed over it would hide the writing as well.
      def picked_image
        upload = @attributes[:featured_image]
        PreviewImage.from(upload) if upload.present?
      rescue MediaUploader::Error
        nil
      end
  end
end
