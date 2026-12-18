module Wordpress
  # Post content arrives full of absolute URLs pointing at the old site:
  #
  #   <img src="https://techandfi.com/wp-content/uploads/2024/01/foo.jpg"
  #        srcset="...foo-300x200.jpg 300w, ...foo-1024x683.jpg 1024w">
  #
  # Because uploads keep their original key in the bucket, making those work
  # again is a host substitution and nothing more — no markup parsing, and every
  # srcset variant is fixed by the same pass.
  #
  # Links from one post to another get the same treatment, minus the host: the
  # paths are the same on this site, so a link becomes a local path. Naming the
  # old domain would cost every reader a cross-domain redirect once the blog
  # moves, and a local path survives any later move too.
  class ContentRewriter
    # Matches an uploads URL up to the first character that can't appear in one.
    # The srcset separators (space and comma) terminate a match, so each
    # candidate in a srcset list is found individually.
    UPLOAD_URL = %r{
      https?://[^/\s"'<>]+ /wp-content/uploads/ [^\s"'<>\\)\]]+
    }xi

    # An href and its value, in either quote style. Only an href: an address
    # written out in the text is the author's prose, and a block's JSON
    # attributes must keep matching the markup Gutenberg validates them
    # against. Core blocks that link (paragraph, image, button, file) read the
    # address back out of this attribute, so changing it here is safe.
    LINK_HREF = /(?<attr>\bhref\s*=\s*)(?:"(?<double>[^"]*)"|'(?<single>[^']*)')/i

    # The scheme and host of an absolute or protocol-relative URL, and the rest.
    ABSOLUTE_URL = %r{\A(?:https?:)?//[^/?#]+(?<rest>.*)\z}im

    attr_reader :legacy_hosts, :media_base_url

    def initialize(legacy_site_url:, media_base_url: nil)
      @legacy_hosts = Array(legacy_site_url).filter_map { |url| host_of(url) }.uniq
      @media_base_url = media_base_url.to_s.chomp("/")
    end

    # Every uploads URL in the content, de-duplicated, restricted to the hosts
    # this rewriter knows about. Trailing punctuation from prose is trimmed.
    def upload_urls(content)
      content.to_s.scan(UPLOAD_URL)
             .map { |url| url.sub(/[.,;:]+\z/, "") }
             .select { |url| legacy_host?(url) }
             .uniq
    end

    # Uploads onto the media host, then links to the old site onto local paths.
    def rewrite(content) = rewrite_links(rewrite_uploads(content))

    # Points every href at the old site to the same page here, as a local path.
    # Public on its own for wordpress:rewrite_links, which runs it over posts
    # already imported: their uploads were rewritten then, and running that
    # pass again would move an image without registering it for download.
    #
    # A path the redirect table knows — an old date-based permalink — goes
    # straight to its target, so the reader is not redirected a second time.
    # During a first import, a link to a post later in the export misses its
    # redirect, which does not exist yet. The link still works, through that
    # redirect, and re-running the import resolves it. wordpress:rewrite_links
    # does not: by then the link is local, and it only looks at the old host.
    def rewrite_links(content)
      return content if content.blank? || legacy_hosts.empty?

      content.gsub(LINK_HREF) do |match|
        captures = Regexp.last_match
        url = captures[:double] || captures[:single]
        # An uploads URL belongs on the media host, and as a local path it
        # would be a 404: the public routes do not serve files.
        next match if url.match?(UPLOAD_URL) || !legacy_host?(url)

        quote = captures[:double] ? '"' : "'"
        "#{captures[:attr]}#{quote}#{local_path(url)}#{quote}"
      end
    end

    private
      def rewrite_uploads(content)
        return content if content.blank? || media_base_url.blank?

        content.gsub(UPLOAD_URL) do |url|
          trailing = url[/[.,;:]+\z/].to_s
          bare = trailing.empty? ? url : url[0...-trailing.length]

          legacy_host?(bare) ? "#{media_base_url}#{path_of(bare)}#{trailing}" : url
        end
      end

      # The URL without its scheme and host, query and fragment kept as
      # written. A bare domain is the home page.
      def local_path(url)
        rest = url[ABSOLUTE_URL, :rest].to_s
        rest = "/#{rest}" unless rest.start_with?("/")
        path, suffix = rest.split(/(?=[?#])/, 2)

        "#{Redirect.lookup(path)&.to_path || path}#{suffix}"
      end

      def legacy_host?(url)
        return false if legacy_hosts.empty?

        legacy_hosts.include?(host_of(url))
      end

      # EncodedUrl rather than URI.parse: an upload whose filename has accented
      # letters is written into content raw, and URI.parse refuses it, which
      # left the image on the old host and never downloaded it.
      def host_of(url)
        KantanPress::EncodedUrl.call(url).host&.downcase&.delete_prefix("www.")
      rescue URI::InvalidURIError
        nil
      end

      # The path as written, up to any query or fragment, so the host is the
      # only thing a rewrite changes. URI#path would come back percent-encoded
      # for a non-ASCII filename. Only called on a UPLOAD_URL match, so the
      # pattern always finds a path.
      def path_of(url) = url[%r{\Ahttps?://[^/]+(/[^?#]*)}i, 1]
  end
end
