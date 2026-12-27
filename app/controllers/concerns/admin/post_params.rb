module Admin
  # The post form's fields, for the controllers that read the form: PostsController
  # saves it, PostPreviewsController shows it without saving, and
  # PostAutosavesController keeps what was typed.
  module PostParams
    extend ActiveSupport::Concern

    private
      # featured_image and tag_names are permitted so that a submission carrying
      # only one of them still satisfies expect. Neither is a column:
      # Posts::Save and Posts::BuildPreview take them out before assigning.
      def post_params
        params.expect(post: [ :title, :slug, :content, :excerpt, :status, :post_type,
                              :published_at, :featured_media_item_id,
                              :featured_image, :tag_names,
                              { category_ids: [] } ])
      end

      # Which page in the browser this comes from: see PostAutosave.known_to.
      def sent_from = { page_token: params[:page_token].to_s, seen: params[:seen].to_s }
  end
end
