module Posts
  # Saves the post form: all of it, or none of it.
  #
  # The transaction is what makes a refusal true. On a post that exists,
  # category_ids= and tags << write at once, so a save that was refused for a
  # blank title had changed the live post's categories already.
  class Save
    # attributes is the form's post hash, as Admin::PostParams permits it. True
    # when saved. When not, the database is as it was, and the post holds what
    # the author typed, with the reasons in its errors, for the form to show.
    def self.call(post, attributes) = new(post, attributes).call

    def initialize(post, attributes)
      @post = post
      @attributes = attributes.to_h.with_indifferent_access
    end

    def call
      problems = tag_problems
      image = store_image(problems) if problems.empty?
      saved = false

      Post.transaction do
        assign(image)
        saved = problems.empty? && add_tags_and_save
        raise ActiveRecord::Rollback unless saved
      end

      problems.each { |problem| @post.errors.add(:base, problem) }
      saved
    end

    private
      # featured_image and new_tag_names are form fields, not columns.
      def assign(image)
        @post.assign_attributes(@attributes.except(:featured_image, :new_tag_names))
        @post.featured_media_item = image if image
      end

      def add_tags_and_save
        @post.add_tag_names(@attributes[:new_tag_names])
        @post.save
      end

      def tag_problems
        Tag.from_names(@attributes[:new_tag_names]).select { |tag| tag.slug.blank? }.map do |tag|
          "The tag “#{tag.name}” needs at least one Latin letter or number. Its web address is made from them."
        end
      end

      # Outside the transaction, which holds SQLite's one write lock: this can
      # be a request to a bucket. After the tags are checked, so a refusal that
      # can be known first leaves no stored file behind.
      def store_image(problems)
        upload = @attributes[:featured_image]
        MediaUploader.new.call(upload) if upload.present?
      rescue MediaUploader::Error, ObjectStore::UploadError => e
        problems << "Featured image: #{e.message}"
        nil
      end
  end
end
