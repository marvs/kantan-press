module Posts
  # Keeps what an author typed and did not save, as a PostAutosave. The post
  # stays as it is.
  #
  # Only the fields that differ from the saved post are kept. So what someone
  # changes elsewhere in the meantime, such as the status, still shows in the
  # editor, and an autosave with nothing left in it goes.
  class Autosave
    KEPT = [ *Post::FORM_COLUMNS, "category_ids", "tag_names" ].freeze

    # The same post is open in another tab, or on another device, and more was
    # typed there since. This page never showed that, so it may not replace it.
    class NewerExists < StandardError; end

    # attributes is the form's post hash, as Admin::PostParams permits it. A post
    # that is not created yet has a token in place of the post. based_on is the
    # updated_at of the post when the author opened the page. page_token and seen
    # say what that page knows of: see PostAutosave.known_to.
    #
    # Returns the autosave, or nil when there is nothing to keep.
    def self.call(user:, attributes:, page_token:, seen: nil, post: nil, token: nil, based_on: nil)
      new({ user: user, post: post, token: token }, attributes, based_on, { page_token: page_token, seen: seen }).call
    end

    def initialize(key, attributes, based_on, sent_from)
      @key = key
      @attributes = attributes.to_h.with_indifferent_access
      @based_on = based_on
      @sent_from = sent_from
      # Not the post that was given: after a refused save that one holds what
      # was typed.
      @saved = key[:post] ? Post.find(key[:post].id) : Post.new
    end

    def call
      autosave = PostAutosave.find_or_initialize_by(@key)
      raise NewerExists if autosave.persisted? && !PostAutosave.known_to(**@sent_from).exists?(autosave.id)

      if changes.any?
        autosave.update!(fields: changes, based_on: @based_on, page_token: @sent_from[:page_token])
        autosave
      elsif autosave.persisted?
        autosave.destroy!
        nil
      end
    rescue ActiveRecord::RecordNotUnique
      # Two tabs sent the first one at the same moment. The row is there now.
      retry
    end

    private
      def changes = @changes ||= @attributes.slice(*KEPT).reject { |name, value| as_saved?(name, value) }

      def as_saved?(name, value)
        case name
        when "category_ids" then Array(value).compact_blank.map(&:to_i).sort == @saved.category_ids.sort
        when "tag_names" then value.to_s.strip == @saved.tag_names
        else text(typed[name]) == text(@saved[name])
        end
      end

      # The form sends text. A post turns it into what the columns hold, such as
      # a time, or nothing for an empty choice.
      def typed = @typed ||= Post.new(@attributes.slice(*Post::FORM_COLUMNS))

      # A browser sends a line break as two characters.
      def text(value) = value.to_s.gsub("\r\n", "\n")
  end
end
