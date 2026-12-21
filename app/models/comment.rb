class Comment < ApplicationRecord
  # Limits on a comment a reader sends from the form. An imported comment is
  # not held to them: it is whatever WordPress stored.
  MAX_AUTHOR_NAME_LENGTH = 100
  MAX_CONTENT_LENGTH = 5_000

  belongs_to :post
  belongs_to :parent, class_name: "Comment", optional: true
  has_many :replies, class_name: "Comment", foreign_key: :parent_id, dependent: :destroy, inverse_of: :parent

  validates :content, presence: true

  # The :reader context is the form. Save with context: :reader to apply it;
  # the importer saves without a context, so a WordPress comment with no name
  # still imports.
  validates :author_name, presence: true, length: { maximum: MAX_AUTHOR_NAME_LENGTH }, on: :reader
  validates :content, length: { maximum: MAX_CONTENT_LENGTH }, on: :reader

  # trashed_at is set while the comment is in the admin's Trash. approved is
  # left as it was, so Restore puts the comment back as it was.
  scope :kept, -> { where(trashed_at: nil) }
  scope :trashed, -> { where.not(trashed_at: nil) }

  # Every public query goes through .approved (Post#approved_comments, the
  # reply checks), so a trashed comment never shows on the site.
  scope :approved, -> { kept.where(approved: true) }
  scope :held, -> { kept.where(approved: false) }
  scope :oldest_first, -> { order(:published_at) }
end
