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
        fields = params.expect(post: [ :title, :slug, :content, :excerpt, :status, :post_type,
                                       :published_at, :featured_media_item_id,
                                       :featured_image, :tag_names,
                                       { category_ids: [] } ])
        fields[:published_at] = moment(fields[:published_at].to_s) if fields.key?(:published_at)
        fields
      end

      # The field sends "2026-12-28T09:00", without a zone, so the page says which
      # one it showed. The owner can choose another zone while the page is open, or
      # while an autosave waits, and nine o'clock would then be another moment. A
      # page that says none was opened before the app had zones, and was in UTC.
      #
      # Nil for an empty field, and for what no browser sends. Not zone.parse, which
      # finds a date in almost any text.
      def moment(typed)
        zone = ActiveSupport::TimeZone[params[:time_zone].to_s] || ActiveSupport::TimeZone["UTC"]

        zone.iso8601(typed).utc.iso8601
      rescue ArgumentError
        nil
      end

      # Which page in the browser this comes from: see PostAutosave.known_to.
      def sent_from = { page_token: params[:page_token].to_s, seen: params[:seen].to_s }
  end
end
