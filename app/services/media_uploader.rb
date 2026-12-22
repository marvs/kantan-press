# Handles an image uploaded from the block editor, as opposed to one pulled in
# by the WordPress importer.
#
# New uploads follow the same "wp-content/uploads/YYYY/MM/name.ext" convention
# as imported ones so the whole bucket has a single key scheme, and so an
# imported post and a new one produce indistinguishable URLs.
class MediaUploader
  class Error < StandardError; end

  MAX_BYTES = 25.megabytes
  PERMITTED_TYPES = %w[image/jpeg image/png image/gif image/webp image/avif image/svg+xml].freeze

  # The type and the bytes of an image call would accept, for a caller that shows
  # one without storing it. Raises Error for anything else.
  def self.read(upload)
    # params[:file] is whatever the request sent; a hand-made POST can make it
    # a string, which has no name or type to check.
    raise Error, "No file was received." unless upload.respond_to?(:original_filename)

    content_type = normalize_type(upload)
    raise Error, "#{content_type} is not an allowed image type." unless PERMITTED_TYPES.include?(content_type)

    # Checked before reading: a cap applied once the bytes are already a Ruby
    # string caps nothing that matters.
    raise Error, "File is larger than #{MAX_BYTES / 1.megabyte}MB." if upload.size > MAX_BYTES

    body = upload.read
    raise Error, "File is empty." if body.blank?

    [ content_type, body ]
  end

  def self.normalize_type(upload)
    declared = upload.content_type.to_s.split(";").first&.strip
    return declared if declared.present? && declared != "application/octet-stream"

    Rack::Mime.mime_type(File.extname(upload.original_filename.to_s), "application/octet-stream")
  end
  private_class_method :normalize_type

  def initialize(store: ObjectStore.current, clock: Time)
    @store = store
    @clock = clock
  end

  def call(upload)
    content_type, body = self.class.read(upload)

    key = unique_key_for(upload.original_filename)
    @store.upload(key: key, io: StringIO.new(body), content_type: content_type)

    MediaItem.create!(
      key: key,
      filename: File.basename(key),
      content_type: content_type,
      byte_size: body.bytesize,
      title: File.basename(upload.original_filename.to_s, ".*"),
      status: :stored,
      uploaded_at: @clock.current
    )
  end

  private
    # Mirrors WordPress's uploads layout, and appends a short suffix rather than
    # overwriting when a name is already taken.
    def unique_key_for(original_filename)
      now = @clock.current
      extension = File.extname(original_filename.to_s)
      base = File.basename(original_filename.to_s, ".*").parameterize.presence || "upload"
      prefix = format("wp-content/uploads/%04d/%02d", now.year, now.month)

      candidate = "#{prefix}/#{base}#{extension.downcase}"
      return candidate unless MediaItem.exists?(key: candidate)

      "#{prefix}/#{base}-#{SecureRandom.hex(4)}#{extension.downcase}"
    end
end
