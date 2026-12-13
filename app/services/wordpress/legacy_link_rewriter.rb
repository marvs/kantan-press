module Wordpress
  # Points links between posts at this site instead of the old domain, for
  # posts that are already in the database.
  #
  # The importer used to leave those links alone, because the blog kept its
  # domain and the paths resolve the same way here. Once it moves, every such
  # link is a cross-domain redirect, and search engines want a site's own
  # links to name its own addresses. New imports rewrite them already; this
  # catches up everything imported before that, and anything written since by
  # pasting an old address into the editor.
  #
  # Reports by default and writes only when applied, because it edits content
  # in bulk and there is no undo short of re-importing.
  class LegacyLinkRewriter
    Result = Struct.new(:checked, :changed, :applied, keyword_init: true)

    def self.call(legacy_site_url:, apply: false) = new(legacy_site_url: legacy_site_url, apply: apply).call

    def initialize(legacy_site_url:, apply: false)
      # Links only. The images were moved and queued for download at import;
      # moving one now would point it at an object nobody fetched.
      @rewriter = ContentRewriter.new(legacy_site_url: legacy_site_url)
      @apply = apply
    end

    def call
      checked = 0
      changed = []

      # One transaction, so a post that fails to save leaves every post as it
      # was rather than half the site rewritten.
      Post.transaction do
        Post.find_each do |post|
          checked += 1
          rewritten = @rewriter.rewrite_links(post.content)
          next if rewritten == post.content

          changed << post
          # update! rather than update_columns: content_plain is derived from
          # content in a callback, and a write that skips it leaves it stale.
          post.update!(content: rewritten) if @apply
        end
      end

      Result.new(checked: checked, changed: changed, applied: @apply)
    end
  end
end
