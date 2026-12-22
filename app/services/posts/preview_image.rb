module Posts
  # A featured image picked from the author's computer and not saved yet. It is
  # a MediaItem, so the drops and the views show it like any other, but its url
  # is a data: URL: the file travels inside the page and is stored nowhere.
  class PreviewImage < MediaItem
    attr_accessor :data_url

    # Raises MediaUploader::Error for a file a save would refuse. That check is
    # also what makes the type safe to print into the page: it is one of a short
    # list, not whatever the browser declared.
    def self.from(upload)
      content_type, bytes = MediaUploader.read(upload)

      new(status: :stored, content_type: content_type, byte_size: bytes.bytesize,
          title: File.basename(upload.original_filename.to_s, ".*"),
          filename: File.basename(upload.original_filename.to_s),
          data_url: "data:#{content_type};base64,#{[ bytes ].pack("m0")}").tap(&:readonly!)
    end

    def url = data_url
  end
end
