module Posts
  # What an author can go on with, the last edited first: the cards above the
  # list of posts. These are drafts, posts with unsaved changes, and new posts
  # that are not created yet.
  class Unfinished
    # post holds what was typed, and is not for saving. autosave is nil for a
    # draft that has no unsaved changes.
    Item = Data.define(:post, :autosave) do
      def created? = post.persisted?
      def edited_at = autosave ? autosave.updated_at : post.updated_at
    end

    # limit is how many there are at most. Only posts that are not created yet
    # can make it more: each of them is here, because nothing else in the admin
    # leads to one.
    def self.call(user:, limit:) = new(user, limit).call

    def initialize(user, limit)
      @user = user
      @limit = limit
    end

    def call
      items = (autosaved + drafts).sort_by(&:edited_at).reverse
      newest = items.first(@limit)

      newest + items.drop(@limit).reject(&:created?)
    end

    private
      def autosaved
        @autosaved ||= @user.post_autosaves.includes(:post).map do |autosave|
          post = autosave.post || Post.new
          # Only what a card shows. PostAutosave#apply_to asks for the topics too.
          post.assign_attributes(autosave.fields.slice("title", "content"))
          Item.new(post: post, autosave: autosave)
        end
      end

      def drafts
        Post.draft.where.not(id: autosaved.map { |item| item.post.id }.compact)
            .order(updated_at: :desc, id: :desc).limit(@limit)
            .map { |post| Item.new(post: post, autosave: nil) }
      end
  end
end
