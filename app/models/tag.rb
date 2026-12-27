class Tag < ApplicationRecord
  include Sluggable

  has_many :post_tags, dependent: :destroy
  has_many :posts, through: :post_tags

  validates :name, presence: true

  # Themes::Drops::SiteDrop calls this on Tag and on Category through one method,
  # so a search for "Tag.alphabetical" does not find it.
  scope :alphabetical, -> { order(:name) }

  # The tags that posts have, the most used first.
  scope :in_use, -> { joins(:post_tags).group(:id).order(Arel.sql("COUNT(*) DESC"), :name) }

  # The tags a comma-separated list names, each once: the existing tag where
  # there is one, else a new one that is not saved. preferred are tags to try
  # first, for a post that has one of two tags with the same name.
  #
  # The name counts before the slug, because WordPress lets the author choose the
  # slug: an imported "LLM" can have the slug "local-llm". A slug is made of a to
  # z and digits, so a new name like 日本 gives a blank one and cannot be saved.
  def self.from_names(names, preferred: [])
    names.to_s.split(",").map(&:strip).compact_blank.map do |name|
      slug = name.parameterize

      preferred.find { |tag| tag.name.casecmp?(name) } ||
        find_by("name = ? COLLATE NOCASE", name) ||
        (find_by(slug: slug) if slug.present?) ||
        new(name: name, slug: slug)
    end.uniq { |tag| tag.slug.presence || tag.name }
  end
end
