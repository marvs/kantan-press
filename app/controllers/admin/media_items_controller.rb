module Admin
  class MediaItemsController < BaseController
    include Paging

    PER_PAGE = 40

    def index
      @status = params[:status].to_s.presence_in(MediaItem.statuses.keys)
      @counts = MediaItem.group(:status).count

      scope = @status ? MediaItem.where(status: @status) : MediaItem.all
      @media_items = rows_of_page(scope.recent, PER_PAGE)
      redirect_past_the_end
    end

    def show
      @media_item = MediaItem.find(params[:id])
    end

    # Called by the block editor's image block, and for the featured image. Returns
    # the shape Gutenberg's media upload contract expects, so the block renders
    # immediately. The file name is for the dialog of the featured image.
    def upload
      media_item = MediaUploader.new.call(params[:file])

      render json: {
        id: media_item.id,
        url: media_item.url,
        link: media_item.url,
        alt: media_item.alt_text.to_s,
        caption: "",
        title: media_item.title.to_s,
        filename: media_item.filename,
        mime: media_item.content_type,
        type: media_item.content_type.to_s.split("/").first,
        subtype: media_item.content_type.to_s.split("/").last
      }, status: :created
    rescue MediaUploader::Error => e
      render json: { error: e.message }, status: :unprocessable_content
    rescue ObjectStore::UploadError => e
      render json: { error: as_sentence(e.message) }, status: :bad_gateway
    end

    def destroy
      media_item = MediaItem.find(params[:id])
      ObjectStore.current.delete(media_item.key) if media_item.stored?
      media_item.destroy

      redirect_to admin_media_items_path(page_params.compact_blank), notice: "#{media_item.filename} deleted."
    end

    def retry_fetch
      media_item = MediaItem.find(params[:id])
      media_item.update(status: :pending, fetch_error: nil)
      Wordpress::FetchMediaJob.perform_later(media_item.id)

      redirect_back fallback_location: admin_media_item_path(media_item), notice: "Retrying the download of #{media_item.filename}."
    end

    def retry_all_failed
      items = MediaItem.failed
      count = items.count
      items.find_each do |item|
        item.update(status: :pending, fetch_error: nil)
        Wordpress::FetchMediaJob.perform_later(item.id)
      end

      redirect_to admin_media_items_path, notice: "Retrying #{helpers.pluralize(count, "download")}."
    end

    private
      def list_path(page) = admin_media_items_path(status: @status, page: page_param(page))
  end
end
