class MediaItem < ApplicationRecord
  has_many :posts, foreign_key: :featured_media_item_id, dependent: :nullify, inverse_of: :featured_media_item

  # Rows are created up front by the WordPress import and filled in by
  # Wordpress::FetchMediaJob, so each one carries its own fetch state.
  enum :status, { pending: "pending", stored: "stored", failed: "failed" }, validate: true

  # A key names a month: wp-content/uploads/2026/05/photo.png. That is the
  # file's own date. created_at is not: an import gives all its files one date.
  MONTH_IN_KEY = %r{\Awp-content/uploads/(\d{4})/(0[1-9]|1[0-2])/}

  # The same in SQL, as text that sorts: "2026/05". The 20th character is the
  # first one after "wp-content/uploads/".
  NEWEST_MONTH_FIRST = <<~SQL.squish.freeze
    CASE WHEN media_items.key GLOB 'wp-content/uploads/[0-9][0-9][0-9][0-9]/[01][0-9]/*'
         THEN substr(media_items.key, 20, 7)
         ELSE strftime('%Y/%m', media_items.created_at) END DESC
  SQL

  validates :key, presence: true, uniqueness: true
  validates :filename, presence: true

  scope :recent, -> { order(Arel.sql(NEWEST_MONTH_FIRST), created_at: :desc, id: :desc) }
  scope :images, -> { where("content_type LIKE 'image/%'") }
  scope :awaiting_fetch, -> { where(status: %w[pending failed]) }

  # Public URL as it appears in post content. Built from the CDN host rather
  # than the bucket endpoint so the provider can change without another pass
  # over every post body.
  def url
    File.join(KantanPress::Config.media_base_url, key)
  end

  def image? = content_type.to_s.start_with?("image/")

  def dimensions
    "#{width} × #{height}" if width && height
  end

  # The first day of the month in the key, or of the month the row was made in.
  # That one is in UTC, as in NEWEST_MONTH_FIRST: SQLite has no other time zone.
  def month
    year, number = key.match(MONTH_IN_KEY)&.captures
    year ? Date.new(year.to_i, number.to_i) : created_at.utc.to_date.beginning_of_month
  end
end
