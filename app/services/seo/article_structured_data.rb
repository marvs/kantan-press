module Seo
  # JSON-LD that tells a search engine a post is a blog article, and who wrote
  # it and when. Google reads it for article results.
  #
  # The app puts it before </head> (ThemedRendering#with_head_tags, and the ERB
  # post view), the same way it puts in the analytics tag. Nobody would notice
  # it missing from a theme that forgot to print it.
  class ArticleStructuredData
    def self.call(post, url:) = new(post, url:).call

    def initialize(post, url:)
      @post = post
      @url = url
    end

    # Nil for a page: BlogPosting says the page is a blog post, and /about/ is
    # not one.
    def call
      return unless @post.type_post?

      # json_escape turns <, > and & into \u003c and its siblings, so a title
      # that contains "</script>" cannot end the element early. A JSON parser
      # reads the escapes back as the original characters. Rails' to_json does
      # the same by default, but that is a global setting; this does not depend
      # on it.
      %(<script type="application/ld+json">#{ERB::Util.json_escape(data.to_json)}</script>).html_safe
    end

    private
      # No dateModified: every imported post carries the updated_at of the bulk
      # link rewrite, and Google would read it as the day they all changed. No
      # publisher or description: Google's article guidance does not use them.
      def data
        {
          "@context" => "https://schema.org",
          "@type" => "BlogPosting",
          "headline" => @post.title,
          "datePublished" => @post.published_at&.utc&.iso8601,
          "author" => author,
          "image" => image_url,
          "mainEntityOfPage" => @url
        }.compact
      end

      # The byline, never the email: the email is the author's sign-in name.
      def author
        name = @post.author&.byline.presence
        { "@type" => "Person", "name" => name } if name
      end

      def image_url
        media = @post.featured_media_item
        media.url if media&.stored?
      end
  end
end
