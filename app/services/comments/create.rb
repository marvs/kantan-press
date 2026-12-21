module Comments
  # Saves a comment a reader sent from the form under a post: a name, the text,
  # and optionally the comment it replies to. Returns the comment, saved, or
  # unsaved with errors for the form to show.
  #
  # The fields are checked before the Turnstile token. A token is good once, so
  # checking it for input that fails anyway costs a call to Cloudflare and
  # gains nothing.
  class Create
    TURNSTILE_ERROR = "We could not confirm that you are not a robot. Please try again."

    def self.call(...) = new(...).call

    def initialize(post:, params:, turnstile_token:)
      @post = post
      @params = params
      @turnstile_token = turnstile_token
    end

    def call
      comment = Comment.new(
        post: @post,
        author_name: text(:author_name),
        content: text(:content),
        parent: parent,
        approved: KantanPress::Config.publish_new_comments?,
        published_at: Time.current
      )

      return comment unless comment.valid?(:reader)

      unless TurnstileVerifier.call(@turnstile_token)
        comment.errors.add(:base, TURNSTILE_ERROR)
        return comment
      end

      comment.save!(context: :reader)
      comment
    end

    private
      # permit lets an uploaded file through as a scalar, and a hand-made POST
      # can send an array or a hash. Anything but a string is blank.
      #
      # \r\n becomes \n. A browser counts a line break as one character for
      # maxlength and then sends it as two, so without this a comment the form
      # accepted could fail the length check here.
      def text(name)
        value = @params[name.to_s]
        value.is_a?(String) ? value.gsub("\r\n", "\n").strip : ""
      end

      # Only a shown comment on this post. The reader cannot see a held one, so
      # the form cannot have offered it; anything else becomes a top-level
      # comment rather than an error the reader cannot fix.
      def parent
        id = @params["parent_id"]
        return unless id.is_a?(String) && id.match?(/\A\d+\z/)

        @post.comments.approved.find_by(id: id)
      end
  end
end
