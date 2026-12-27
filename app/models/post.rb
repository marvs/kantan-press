class Post < ApplicationRecord
  include Sluggable

  # The columns that have a field in the editor.
  FORM_COLUMNS = %w[title slug content excerpt status post_type published_at featured_media_item_id].freeze

  belongs_to :author, class_name: "User", optional: true
  belongs_to :featured_media_item, class_name: "MediaItem", optional: true

  has_many :post_categories, dependent: :destroy
  has_many :categories, through: :post_categories
  has_many :post_tags, dependent: :destroy
  has_many :tags, through: :post_tags
  has_many :comments, dependent: :destroy
  has_many :autosaves, class_name: "PostAutosave", dependent: :delete_all

  enum :status, { draft: "draft", published: "published" }, validate: true
  enum :post_type, { post: "post", page: "page" }, prefix: :type, validate: true

  # The editor's title field wraps, so what is pasted there can hold a line break.
  normalizes :title, with: ->(title) { title.gsub(/\s*\R\s*/, " ") }

  validates :title, presence: true

  scope :live, -> { published.where(published_at: ..Time.current) }
  scope :newest_first, -> { order(published_at: :desc, id: :desc) }
  # ESCAPE, because SQLite reads the backslash from sanitize_sql_like only when
  # the clause names it. Without it, a search for "%" finds every post.
  scope :title_contains, ->(text) { where("title LIKE ? ESCAPE '\\'", "%#{sanitize_sql_like(text)}%") }
  scope :in_month, ->(year, month) {
    start = Date.new(year.to_i, month.to_i, 1)
    where(published_at: start.beginning_of_day..start.end_of_month.end_of_day)
  }

  before_save :set_published_at
  before_save :set_content_plain

  # Whether a reader can open it: what Post.live asks the database. A published
  # post with a date to come is scheduled, and answers 404 until then.
  def live? = published? && published_at.present? && published_at <= Time.current
  def scheduled? = published? && !live?

  # The post as the database has it. After a refused save this one holds what was
  # typed, while readers still see the other.
  def as_saved = Post.new(attributes.merge(attributes_in_database)).tap(&:readonly!)

  def approved_comments = comments.approved.order(:published_at)

  # The tags in one line, as the editor's field has them.
  def tag_names = tags.map(&:name).sort_by(&:downcase).join(", ")

  # The tags such a line names. A new one is not saved.
  #
  # The post's own line gives back the post's own tags, without reading the
  # names: an imported tag can have a comma in its name, and a save that did not
  # touch the field would split it in two.
  def tags_named(line)
    line.to_s.strip == tag_names ? tags.to_a : Tag.from_names(line, preferred: tags)
  end

  private
    def set_published_at
      self.published_at ||= Time.current if published?
    end

    # The body is block markup, which is not searchable text: a query for
    # "image" would match every wp-block-image wrapper. Store the readable form
    # beside it, using the same extraction excerpts and word counts already use.
    #
    # Guarded on the body actually changing so an unrelated save — publishing,
    # say — does not re-strip several kilobytes of markup for nothing.
    def set_content_plain
      self.content_plain = KantanPress::PlainText.call(content) if will_save_change_to_content?
    end
end
