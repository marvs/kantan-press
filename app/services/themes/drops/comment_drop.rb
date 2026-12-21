module Themes
  module Drops
    class CommentDrop < BaseDrop
      # Comment bodies are the one field on the public site that was written by
      # someone other than the author, so this is the only drop that sanitizes
      # rather than escapes: simple_format matches how the site has always
      # rendered imported comments.

      # reply comes from the thread order: true when the comment shows under
      # its parent. A reply whose parent is hidden shows at the top level, so it
      # is not the same as having a parent_id. reply_url is nil while comments
      # are closed.
      def initialize(comment, reply: comment.parent_id.present?, reply_url: nil)
        @comment = comment
        @reply = reply
        @reply_url = reply_url
        super()
      end

      def id = @comment.id
      def author_name = h(@comment.author_name.presence || "Anonymous")
      def content_html = view.simple_format(@comment.content.to_s).to_s
      def published_at = @comment.published_at
      def reply = @reply

      # The avatar: letters for the circle, and a hue for its colour. A theme
      # writes the hue into a style attribute, so it is a plain integer.
      def initials = h(avatar.initials)
      def avatar_hue = avatar.hue

      # Where a Reply link points: the post with this comment chosen as the
      # parent. The route helper builds it from the slug and the id and
      # URL-encodes the slug, so it needs no HTML escaping. Nil while there is
      # no form, so {% if comment.reply_url %} hides the link.
      def reply_url = @reply_url

      # Escaped, and empty unless http or https (KantanPress::SafeUrl), so
      # {% if comment.author_url != blank %} leaves the name unlinked.
      def author_url = h(KantanPress::SafeUrl.call(@comment.author_url).to_s)

      private
        def avatar = @avatar ||= Comments::Avatar.call(@comment.author_name)
    end
  end
end
