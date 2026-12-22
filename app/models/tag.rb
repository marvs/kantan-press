class Tag < ApplicationRecord
  include Sluggable

  has_many :post_tags, dependent: :destroy
  has_many :posts, through: :post_tags

  validates :name, presence: true

  scope :alphabetical, -> { order(:name) }

  # The tags a comma-separated list names, each once: the existing tag where
  # there is one, else a new one that is not saved.
  #
  # A slug is made of a to z and digits, so a name like 日本 gives a blank one and
  # cannot be saved. It can still name a tag that exists, because WordPress lets
  # the author choose the slug, so such a name is looked up by itself.
  def self.from_names(names)
    names.to_s.split(",").map(&:strip).compact_blank.map do |name|
      slug = name.parameterize
      existing = slug.present? ? find_by(slug: slug) : find_by(name: name)

      existing || new(name: name, slug: slug)
    end.uniq { |tag| tag.slug.presence || tag.name }
  end
end
