# Handles an image uploaded from the block editor, as opposed to one pulled in
# by the WordPress importer.
#
# New uploads follow the same "wp-content/uploads/YYYY/MM/name.ext" convention
# as imported ones so the whole bucket has a single key scheme, and so an
# imported post and a new one produce indistinguishable URLs.
class MediaUploader
  class Error < StandardError; end

  MAX_BYTES = 25.megabytes

  # What an error calls each type, and how the name of such a file can end. The
  # keys are the types that may be uploaded, the same that ImageType knows.
  NAMES = { "image/jpeg" => "a JPEG", "image/png" => "a PNG", "image/gif" => "a GIF",
            "image/webp" => "a WebP", "image/avif" => "an AVIF", "image/svg+xml" => "an SVG" }.freeze
  EXTENSIONS = { "image/jpeg" => %w[.jpg .jpeg], "image/png" => %w[.png], "image/gif" => %w[.gif],
                 "image/webp" => %w[.webp], "image/avif" => %w[.avif], "image/svg+xml" => %w[.svg] }.freeze

  # The type and the bytes of an image call would accept, for a caller that shows
  # one without storing it. Raises Error for anything else.
  def self.read(upload)
    # params[:file] is whatever the request sent; a hand-made POST can make it
    # a string, which has no name or type to check.
    raise Error, "No file was received." unless upload.respond_to?(:original_filename)

    content_type = declared_type(upload)
    unless NAMES.key?(content_type)
      raise Error, "#{content_type} is not an allowed image type. Use JPEG, PNG, GIF, WebP, AVIF or SVG."
    end

    # Checked before reading: a cap applied once the bytes are already a Ruby
    # string caps nothing that matters.
    raise Error, "File is larger than #{MAX_BYTES / 1.megabyte}MB." if upload.size > MAX_BYTES

    body = upload.read
    raise Error, "File is empty." if body.blank?

    check_content(content_type, body, upload.original_filename.to_s)

    [ content_type, body ]
  end

  # What the upload says it is. check_content finds out if that is true.
  def self.declared_type(upload)
    declared = upload.content_type.to_s.split(";").first&.strip
    return declared if declared.present? && declared != "application/octet-stream"

    Rack::Mime.mime_type(File.extname(upload.original_filename.to_s), "application/octet-stream")
  end
  private_class_method :declared_type

  def self.check_content(declared, body, filename)
    actual = KantanPress::ImageType.call(body)
    return if actual == declared

    unless actual
      raise Error, "The file is not #{NAMES[declared]} image, whatever its name says. " \
                   "Save it as a JPEG, PNG or WebP image first."
    end

    raise Error, "The file is #{NAMES[actual]} image, not #{NAMES[declared]}. " \
                 "Rename it to #{File.basename(filename, ".*")}#{EXTENSIONS[actual].first}, then upload it again."
  end
  private_class_method :check_content

  def initialize(store: ObjectStore.current, clock: Time)
    @store = store
    @clock = clock
  end

  def call(upload)
    content_type, body = self.class.read(upload)

    key = unique_key_for(upload.original_filename, content_type)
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
    def unique_key_for(original_filename, content_type)
      now = @clock.current
      extension = extension_for(original_filename, content_type)
      base = File.basename(original_filename.to_s, ".*").parameterize.presence || "upload"
      prefix = format("wp-content/uploads/%04d/%02d", now.year, now.month)

      candidate = "#{prefix}/#{base}#{extension}"
      return candidate unless MediaItem.exists?(key: candidate)

      "#{prefix}/#{base}-#{SecureRandom.hex(4)}#{extension}"
    end

    # From the type, not from the name. With the disk backend the web server goes
    # by the name alone, and a PNG called photo.html would be served as a page.
    def extension_for(original_filename, content_type)
      allowed = EXTENSIONS.fetch(content_type)

      allowed.find { |extension| extension == File.extname(original_filename.to_s).downcase } || allowed.first
    end
end
