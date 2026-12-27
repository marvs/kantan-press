# What an author typed in the post editor and did not save. post_autosave.js
# sends it while they type, and the editor opens with it the next time.
#
# It never changes the post: only "Save post" does. Readers, the list and the
# search have the saved post, and a draft keeps the text that was last saved.
#
# There is one for each author and post. A new post has no id yet, so a token
# in the address of its editor stands for it until the post is created.
class PostAutosave < ApplicationRecord
  TOKEN = /\A[a-zA-Z0-9]{24}\z/

  belongs_to :user
  belongs_to :post, optional: true

  validates :token, format: { with: TOKEN }, unless: :post
  validates :token, absence: true, if: :post

  scope :newest_first, -> { order(updated_at: :desc, id: :desc) }

  # What a page in the browser may write over or take away: the autosave it wrote
  # itself, and the one it opened with. When the same post is open in another tab,
  # or on another device, a newer one can be there that this page never showed.
  #
  # page_token is the name that the page gave itself, and seen the updated_at that
  # came with the page.
  scope :known_to, ->(page_token:, seen:) { where(page_token: [ page_token ].compact_blank).or(where(updated_at: seen)) }

  def self.new_token = SecureRandom.alphanumeric(24)

  # Puts what was typed in the post, in memory. The post is read-only from then
  # on: only the author saves it, with the form.
  #
  # Not category_ids=, which writes to the database at once on a saved post. The
  # line of tags stays a line, because it can name tags that do not exist yet:
  # the form shows it as it is. An image or a topic can have been deleted since.
  def apply_to(post)
    post.assign_attributes(fields.slice(*Post::FORM_COLUMNS))
    post.restore_attributes([ "featured_media_item_id" ]) if post.featured_media_item_id && !post.featured_media_item
    post.association(:categories).target = Category.where(id: fields["category_ids"]).to_a if fields.key?("category_ids")
    post.readonly!
  end

  def tag_names = fields["tag_names"]

  # Whether the post was saved after the author opened the page they typed in.
  # The typed text does not have that change then, and to save it takes it away.
  def outdated? = based_on.present? && post.updated_at > based_on
end
