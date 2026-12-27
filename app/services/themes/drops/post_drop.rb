module Themes
  module Drops
    class PostDrop < BaseDrop
      # comment_form_html is the form the app rendered for this post, or nil.
      # Only a single post's page passes one; a post in a list has no form.
      def initialize(post, comment_form_html: nil)
        @post = post
        @comment_form_html = comment_form_html
        super()
      end

      def id = @post.id
      def title = h(@post.title)
      def slug = @post.slug
      def url = routes.post_path(@post.slug)
      def published_at = @post.published_at
      def updated_at = @post.updated_at
      def page = @post.type_page?
      def author_name = h(@post.author&.byline.to_s)

      # The author's own content, emitted exactly as WordPress served it. The
      # embed pass is the one transformation, matching PostsHelper#render_post_body.
      # Memoised: a theme can look for headings in it before it prints it.
      def body_html
        @body_html ||= Wordpress::EmbedRenderer.call(@post.content)
      end

      def excerpt = h(plain_excerpt)

      # A hand-written excerpt may legitimately contain markup, as WordPress
      # allows; without one this falls back to the trimmed plain body.
      def excerpt_html
        @post.excerpt.presence || h(plain_excerpt)
      end

      def word_count = plain_body.split.size

      def categories = @post.categories.map { |category| CategoryDrop.new(category) }
      def tags = @post.tags.map { |tag| TagDrop.new(tag) }
      # Memoised: a theme is free to ask for the count and then loop the
      # comments, and each call would otherwise be another query.
      def comments = comment_drops
      def comment_count = comment_drops.size

      # Two posts to read after this one, see Posts::Related. A query of its own,
      # so for the post's own page, not for each post in a list.
      def related_posts
        @related_posts ||= Posts::Related.call(@post).map { |post| PostDrop.new(post) }
      end

      # Raw: the app rendered it, with the CSRF token, the field names and the
      # Turnstile widget. A theme prints it where the form goes. Nil on a page,
      # in a list, and while the Turnstile keys are missing.
      def comment_form_html = @comment_form_html

      def featured_image
        media = @post.featured_media_item
        MediaItemDrop.new(media) if media&.stored?
      end

      private
        # In thread order, so a reply follows the comment it answers. A reply
        # link only while there is a form to reply with.
        def comment_drops
          @comment_drops ||= Comments::ThreadOrder.call(@post.approved_comments).map do |entry|
            CommentDrop.new(entry.comment, reply: entry.reply, reply_url: (reply_url(entry.comment) if @comment_form_html))
          end
        end

        # replytocom is WordPress's own parameter, so an old reply link from
        # the WordPress site still opens the form for that comment. The form's
        # script opens the dialog over the page, and the anchor puts the comment
        # being answered behind it, so closing the dialog leaves the reader there.
        def reply_url(comment) = routes.post_path(@post.slug, replytocom: comment.id, anchor: "comment-#{comment.id}")

        # String#truncate, not the view helper: the helper escapes its result,
        # and this text is escaped once on the way out by #excerpt.
        def plain_excerpt
          source = @post.excerpt.presence || @post.content

          KantanPress::PlainText.call(source).truncate(220, separator: " ")
        end

        def plain_body
          @plain_body ||= KantanPress::PlainText.call(@post.content)
        end
    end
  end
end
