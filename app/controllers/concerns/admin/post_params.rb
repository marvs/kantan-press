module Admin
  # The post form's fields. Two actions read the same form: PostsController
  # saves it, and PostPreviewsController shows it without saving.
  module PostParams
    extend ActiveSupport::Concern

    private
      # featured_image and new_tag_names are permitted so that a submission
      # carrying only one of them still satisfies expect. Neither is a column:
      # Posts::Save and Posts::BuildPreview take them out before assigning.
      def post_params
        params.expect(post: [ :title, :slug, :content, :excerpt, :status, :post_type,
                              :published_at, :featured_media_item_id,
                              :featured_image, :new_tag_names,
                              { category_ids: [], tag_ids: [] } ])
      end
  end
end
