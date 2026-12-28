require "rails_helper"

RSpec.describe Wordpress::Importer do
  let(:fixture) { Rails.root.join("spec/fixtures/wordpress/techandfi_sample.xml").to_s }

  # The rewriter needs a CDN host to point at; the default disk backend serves
  # from "/media", which is what production would replace with cdn.example.com.
  def import(**options)
    described_class.new(path: fixture, **options).call
  end

  # A hand-written export, for cases the sample fixture does not cover.
  def import_export(body)
    @export_dir ||= Pathname.new(Dir.mktmpdir("kantan-wxr"))
    path = @export_dir.join("export.xml")
    path.write(<<~XML)
      <?xml version="1.0" encoding="UTF-8" ?>
      <rss version="2.0" xmlns:excerpt="http://wordpress.org/export/1.2/excerpt/"
           xmlns:content="http://purl.org/rss/1.0/modules/content/"
           xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:wp="http://wordpress.org/export/1.2/">
      <channel>
        <wp:base_blog_url>https://techandfi.com</wp:base_blog_url>
        #{body}
      </channel>
      </rss>
    XML
    described_class.new(path: path.to_s).call
  end

  after { FileUtils.remove_entry(@export_dir, true) if @export_dir }

  def post_item(id:, slug:, link: "https://techandfi.com/#{slug}/", comments: "", content: "<p>Body of #{slug}.</p>",
                gmt: "2026-05-27 14:51:27", local: "2026-05-27 22:51:27")
    <<~XML
      <item>
        <title><![CDATA[Post #{slug}]]></title>
        <link>#{link}</link>
        <content:encoded><![CDATA[#{content}]]></content:encoded>
        <wp:post_id>#{id}</wp:post_id>
        <wp:post_date><![CDATA[#{local}]]></wp:post_date>
        <wp:post_date_gmt><![CDATA[#{gmt}]]></wp:post_date_gmt>
        <wp:post_name><![CDATA[#{slug}]]></wp:post_name>
        <wp:status><![CDATA[publish]]></wp:status>
        <wp:post_type><![CDATA[post]]></wp:post_type>
        #{comments}
      </item>
    XML
  end

  # approved is WordPress's own value: "1", "0", "spam" or "trash".
  def comment_item(id:, content:, approved: "1", parent: 0, author: "Reader", gmt: "2026-05-28 00:00:00", local: "2026-05-28 08:00:00")
    <<~XML
      <wp:comment>
        <wp:comment_id>#{id}</wp:comment_id>
        <wp:comment_author><![CDATA[#{author}]]></wp:comment_author>
        <wp:comment_date><![CDATA[#{local}]]></wp:comment_date>
        <wp:comment_date_gmt><![CDATA[#{gmt}]]></wp:comment_date_gmt>
        <wp:comment_content><![CDATA[#{content}]]></wp:comment_content>
        <wp:comment_approved><![CDATA[#{approved}]]></wp:comment_approved>
        <wp:comment_parent>#{parent}</wp:comment_parent>
      </wp:comment>
    XML
  end

  def attachment_item(id:, url:)
    <<~XML
      <item>
        <title><![CDATA[#{File.basename(url, ".*")}]]></title>
        <wp:post_id>#{id}</wp:post_id>
        <wp:post_type><![CDATA[attachment]]></wp:post_type>
        <wp:status><![CDATA[inherit]]></wp:status>
        <wp:attachment_url><![CDATA[#{url}]]></wp:attachment_url>
      </item>
    XML
  end

  # WordPress gives a draft its local date only, and an older export can leave
  # GMT out everywhere. The zone of that date is a setting of the old site, and
  # the export does not have it.
  describe "a date without GMT" do
    let(:export) do
      post_item(id: 1, slug: "draft", gmt: "0000-00-00 00:00:00",
                comments: comment_item(id: 5, content: "Hello", gmt: ""))
    end

    it "is in the site's time zone, whoever starts the import" do
      SiteSetting.set(:time_zone, "Asia/Manila")
      import_export(export)

      expect(Time.zone.name).to eq("UTC")
      expect(Post.sole.published_at).to eq(Time.utc(2026, 5, 27, 14, 51, 27))
      expect(Comment.sole.published_at).to eq(Time.utc(2026, 5, 28))
    end

    it "is put right by another import when the owner chooses the zone later" do
      import_export(export)
      expect(Post.sole.published_at).to eq(Time.utc(2026, 5, 27, 22, 51, 27))

      SiteSetting.set(:time_zone, "Asia/Manila")
      import_export(export)
      expect(Post.sole.published_at).to eq(Time.utc(2026, 5, 27, 14, 51, 27))
    end

    it "does not count where there is GMT" do
      SiteSetting.set(:time_zone, "America/New_York")
      import_export(post_item(id: 1, slug: "live", comments: comment_item(id: 5, content: "Hello")))

      expect(Post.sole.published_at).to eq(Time.utc(2026, 5, 27, 14, 51, 27))
      expect(Comment.sole.published_at).to eq(Time.utc(2026, 5, 28))
    end

    # An old site in UTC has the same text for both.
    it "does not count where GMT says the same" do
      SiteSetting.set(:time_zone, "Asia/Manila")
      import_export(post_item(id: 1, slug: "live", gmt: "2026-05-27 14:51:27", local: "2026-05-27 14:51:27"))

      expect(Post.sole.published_at).to eq(Time.utc(2026, 5, 27, 14, 51, 27))
    end
  end

  describe "taxonomies" do
    it "imports categories and links nested ones to their parent" do
      import

      expect(Category.pluck(:slug)).to match_array(%w[ai web-development local-llms])
      expect(Category.find_by(slug: "local-llms").parent).to eq(Category.find_by(slug: "ai"))
      expect(Category.find_by(slug: "ai").wp_term_id).to eq(3)
    end

    it "imports tags" do
      import

      expect(Tag.find_by(slug: "llm")).to have_attributes(name: "LLM", wp_term_id: 21)
    end
  end

  describe "posts" do
    before { import }

    it "imports posts and pages but skips revisions" do
      expect(Post.pluck(:slug)).to match_array(
        %w[local-llm-tool-calls 2016-year-in-review about half-finished]
      )
      expect(Post.find_by(slug: "900-revision-v1")).to be_nil
    end

    it "maps WordPress statuses onto published and draft" do
      expect(Post.find_by(slug: "local-llm-tool-calls")).to be_published
      expect(Post.find_by(slug: "half-finished")).to be_draft
    end

    it "records the post type" do
      expect(Post.find_by(slug: "about")).to be_type_page
      expect(Post.find_by(slug: "local-llm-tool-calls")).to be_type_post
    end

    it "keeps the WordPress id so /?p=ID keeps resolving" do
      expect(Post.find_by(slug: "local-llm-tool-calls").wp_post_id).to eq(900)
    end

    it "parses the GMT publication time" do
      expect(Post.find_by(slug: "local-llm-tool-calls").published_at)
        .to eq(Time.utc(2026, 5, 27, 14, 51, 27))
    end

    it "leaves a never-published draft without a publication time" do
      expect(Post.find_by(slug: "half-finished").published_at).to be_nil
    end

    it "attaches categories and tags" do
      post = Post.find_by(slug: "local-llm-tool-calls")

      expect(post.categories.pluck(:slug)).to eq(%w[ai])
      expect(post.tags.pluck(:slug)).to eq(%w[llm])
    end

    it "resolves the featured image through _thumbnail_id" do
      post = Post.find_by(slug: "local-llm-tool-calls")

      expect(post.featured_media_item.key)
        .to eq("wp-content/uploads/2026/05/qwen3_web_search_result.png")
    end
  end

  describe "block markup" do
    before { import }

    it "preserves block delimiter comments verbatim" do
      content = Post.find_by(slug: "local-llm-tool-calls").content

      expect(content).to include("<!-- wp:paragraph -->", "<!-- /wp:paragraph -->")
      expect(content).to include("<!-- wp:code -->")
    end

    # The blog can move to a new domain, so a link between its own posts must
    # not name the old one. The importer has to do this itself, or re-running
    # an import would put back every link wordpress:rewrite_links fixed.
    it "points article cross-links on the old domain at the same path on this site" do
      content = Post.find_by(slug: "local-llm-tool-calls").content

      expect(content).to include('href="/running-llms-in-intel-laptops/"')
      expect(content).not_to include('href="https://techandfi.com/running-llms-in-intel-laptops/"')
    end
  end

  describe "media" do
    before { import }

    it "registers the attachment under its original uploads key" do
      item = MediaItem.find_by(wp_attachment_id: 901)

      expect(item.key).to eq("wp-content/uploads/2026/05/qwen3_web_search_result.png")
      expect(item).to be_pending
    end

    it "pulls width and height out of the PHP-serialized metadata" do
      expect(MediaItem.find_by(wp_attachment_id: 901)).to have_attributes(width: 1920, height: 1080)
    end

    it "registers the sized variants classic-editor posts link directly" do
      # WordPress only exports the original as an attachment; the "-300x200"
      # file it generated is referenced from post content and nowhere else.
      expect(MediaItem.find_by(key: "wp-content/uploads/2016/12/chart-300x200.jpg")).to be_present
    end

    it "registers uploads that only appear as plain links" do
      expect(MediaItem.find_by(key: "wp-content/uploads/2016/12/chart.jpg")).to be_present
    end

    it "rewrites uploads URLs in block markup onto the media host" do
      content = Post.find_by(slug: "local-llm-tool-calls").content

      expect(content).not_to include("techandfi.com/wp-content/uploads")
      expect(content).to include('src="/media/wp-content/uploads/2026/05/qwen3_web_search_result.png"')
    end

    it "rewrites uploads URLs in classic-editor HTML too" do
      content = Post.find_by(slug: "2016-year-in-review").content

      expect(content).not_to include("techandfi.com/wp-content/uploads")
      expect(content).to include('src="/media/wp-content/uploads/2016/12/chart-300x200.jpg"')
      expect(content).to include('href="/media/wp-content/uploads/2016/12/chart.jpg"')
    end

    it "leaves the image block byte-identical apart from the host, so Gutenberg still validates it" do
      content = Post.find_by(slug: "local-llm-tool-calls").content

      # srcset/sizes are added by WordPress at render time, never stored. Adding
      # them here would make the block fail Gutenberg's validation on edit.
      expect(content).not_to include("srcset", "sizes=")
      expect(content).to include('<figure class="wp-block-image size-large">')
    end

    it "enqueues one fetch job per registered image" do
      expect(Wordpress::FetchMediaJob).to have_been_enqueued.exactly(MediaItem.count).times
    end
  end

  # Modelled on the real techandfi export: WordPress kept the accented
  # letters in this upload's filename, so the attachment URL and the image
  # block in the post body both carry raw UTF-8.
  describe "an upload whose filename has non-ASCII characters" do
    let(:full_size) { "https://techandfi.com/wp-content/uploads/2020/12/pexels-gantas-vaičiulėnas-4323761.jpg" }
    let(:resized) { "https://techandfi.com/wp-content/uploads/2020/12/pexels-gantas-vaičiulėnas-4323761-683x1024.jpg" }
    let(:block) do
      %(<!-- wp:image {"id":1506} -->\n<figure class="wp-block-image"><img src="#{resized}" alt="" class="wp-image-1506"/>) +
        %(<figcaption>Is this you?</figcaption></figure>\n<!-- /wp:image -->)
    end

    def import_it
      import_export(attachment_item(id: 1506, url: full_size) + post_item(id: 1, slug: "your-truth", content: block))
    end

    it "registers the attachment and the size the post uses, under their real filenames" do
      import_it

      expect(MediaItem.pluck(:key)).to contain_exactly(
        "wp-content/uploads/2020/12/pexels-gantas-vaičiulėnas-4323761.jpg",
        "wp-content/uploads/2020/12/pexels-gantas-vaičiulėnas-4323761-683x1024.jpg"
      )
      expect(MediaItem.find_by(wp_attachment_id: 1506).source_url).to eq(full_size)
    end

    it "queues both for download" do
      import_it

      expect(Wordpress::FetchMediaJob).to have_been_enqueued.exactly(2).times
    end

    it "moves the image off the old site, changing nothing but the host" do
      import_it

      expect(Post.find_by(slug: "your-truth").content).to eq(block.sub("https://techandfi.com", "/media"))
    end

    it "reports no errors" do
      expect(import_it[:errors]).to be_empty
    end

    # The two spellings are the same file, so a re-run over an export that
    # has either one must find the row it already made.
    it "treats the percent-encoded spelling as the same image" do
      import_it
      encoded = resized.sub("vaičiulėnas", "vai%C4%8Diul%C4%97nas")

      import_export(post_item(id: 2, slug: "encoded", content: %(<img src="#{encoded}">)))

      expect(MediaItem.count).to eq(2)
    end
  end

  describe "comments" do
    before { import }

    it "imports comments and threads replies to their parent" do
      post = Post.find_by(slug: "local-llm-tool-calls")
      reply = Comment.find_by(wp_comment_id: 12)

      expect(post.comments.count).to eq(2)
      expect(reply.parent).to eq(Comment.find_by(wp_comment_id: 11))
    end

    # WordPress stores a commenter's name HTML-escaped. Every page escapes the
    # name again, so a reader would see "Tom &amp; Jerry".
    it "decodes the HTML entities WordPress stored in an author's name" do
      import_export(post_item(id: 9, slug: "named", comments: comment_item(id: 70, content: "Hi", author: "Tom &amp; Jerry&#039;s")))

      expect(Comment.find_by(wp_comment_id: 70).author_name).to eq("Tom & Jerry's")
    end

    it "carries the approval flag across so spam stays hidden" do
      expect(Comment.find_by(wp_comment_id: 13)).not_to be_approved
      expect(Comment.find_by(wp_comment_id: 11)).to be_approved
    end
  end

  describe "comments in the WordPress Trash" do
    def import_comments(*comments) = import_export(post_item(id: 1, slug: "commented", comments: comments.join))

    it "imports a trashed comment into the Trash, held" do
      import_comments(comment_item(id: 60, content: "Binned", approved: "trash"),
                      comment_item(id: 61, content: "Kept"))

      expect(Comment.find_by(wp_comment_id: 60)).to have_attributes(trashed_at: be_present, approved: false)
      expect(Comment.find_by(wp_comment_id: 61).trashed_at).to be_nil
    end

    # WordPress leaves the replies of a trashed comment approved but stops
    # showing them. Here a thread goes into the Trash whole, so Delete forever
    # never takes a reply the admin could still see.
    it "takes the replies of a trashed comment into the Trash with it" do
      import_comments(comment_item(id: 60, content: "Binned", approved: "trash"),
                      comment_item(id: 62, content: "Reply", parent: 60))

      reply = Comment.find_by(wp_comment_id: 62)
      expect(reply.trashed_at).to be_present
      expect(reply.parent).to eq(Comment.find_by(wp_comment_id: 60))
    end

    # The admin trashed a thread here, and a newer export has a new reply to it.
    # Outside the Trash, Delete forever on the thread would take it unasked.
    # It takes the thread's time, so Restore brings it back with the thread.
    it "puts a new reply to a comment trashed here into the Trash with it" do
      import_comments(comment_item(id: 60, content: "Thread"))
      thread = Comment.find_by(wp_comment_id: 60)
      Comments::Trash.call(thread)

      travel 1.day do
        import_comments(comment_item(id: 60, content: "Thread"), comment_item(id: 63, content: "New reply", parent: 60),
                        comment_item(id: 64, content: "Its reply", parent: 63))
      end

      expect(Comment.where(wp_comment_id: [ 63, 64 ]).pluck(:trashed_at)).to all(eq(thread.reload.trashed_at))
      expect(Comments::Restore.call(thread)).to eq(3)
    end

    # A reply below a reply the admin trashed on its own takes that reply's
    # time, not the thread's, so it never comes back while its parent stays.
    it "puts a new reply into the Trash at the time of the comment it answers" do
      import_comments(comment_item(id: 60, content: "Thread"), comment_item(id: 61, content: "Spam", parent: 60))
      thread = Comment.find_by(wp_comment_id: 60)
      spam = Comment.find_by(wp_comment_id: 61)
      travel(-1.day) { Comments::Trash.call(spam) }
      Comments::Trash.call(thread)

      import_comments(comment_item(id: 60, content: "Thread"), comment_item(id: 61, content: "Spam", parent: 60),
                      comment_item(id: 65, content: "Spam reply", parent: 61))

      expect(Comment.find_by(wp_comment_id: 65).trashed_at).to eq(spam.reload.trashed_at)
    end

    it "puts a new reply to a comment WordPress trashed at that comment's time on a later import" do
      import_comments(comment_item(id: 60, content: "Binned", approved: "trash"))

      travel 1.day do
        import_comments(comment_item(id: 60, content: "Binned", approved: "trash"),
                        comment_item(id: 66, content: "Late reply", parent: 60))
      end

      expect(Comments::Restore.call(Comment.find_by(wp_comment_id: 60))).to eq(2)
    end

    # One import is one action, whatever order the export lists the comments
    # in. Restore on the thread then brings back all that it trashed.
    it "puts every comment one import trashes into the Trash at one time" do
      import_comments(comment_item(id: 62, content: "Reply", approved: "trash", parent: 60),
                      comment_item(id: 60, content: "Binned", approved: "trash"))

      expect(Comments::Restore.call(Comment.find_by(wp_comment_id: 60))).to eq(2)
    end

    # The admin may have trashed it here. The export is older than that choice.
    it "never takes a comment out of the Trash on a later import" do
      import_comments(comment_item(id: 60, content: "Binned", approved: "trash"))
      import_comments(comment_item(id: 60, content: "Binned", approved: "1"))

      expect(Comment.find_by(wp_comment_id: 60).trashed_at).to be_present
    end

    it "keeps the time a comment went into the Trash on a later import" do
      import_comments(comment_item(id: 60, content: "Binned", approved: "trash"))
      trashed_at = Comment.find_by(wp_comment_id: 60).trashed_at

      travel 1.day do
        import_comments(comment_item(id: 60, content: "Binned", approved: "trash"))
      end

      expect(Comment.find_by(wp_comment_id: 60).trashed_at).to eq(trashed_at)
    end
  end

  describe "permalinks" do
    before { import }

    # To the canonical path, slash included, so the old permalink reaches the
    # post in one hop.
    it "creates a redirect when the old permalink was date-based" do
      redirect = Redirect.find_by(from_path: "/2016/12/2016-year-in-review")

      expect(redirect.to_path).to eq("/2016-year-in-review/")
      expect(redirect.status).to eq(301)
    end

    it "creates no redirect when the permalink already matches the slug" do
      expect(Redirect.find_by(from_path: "/local-llm-tool-calls")).to be_nil
    end
  end

  describe "when WordPress term IDs collide with existing records" do
    # Importing a second site — or a sample export followed by the real one —
    # brings term IDs already claimed under different slugs. This used to abort
    # the whole import with a UNIQUE constraint violation.
    it "imports anyway rather than aborting the run" do
      Category.create!(name: "Unrelated", slug: "unrelated", wp_term_id: 3)

      result = import

      expect(result[:errors]).to be_empty
      expect(Post.count).to eq(4)
      expect(Category.find_by(slug: "ai")).to be_present
    end

    it "treats the WordPress id as identity, so a renamed category updates in place" do
      Category.create!(name: "Old Name", slug: "old-name", wp_term_id: 3)

      import

      expect(Category.find_by(wp_term_id: 3)).to have_attributes(name: "AI", slug: "ai")
      expect(Category.find_by(slug: "old-name")).to be_nil
    end

    it "anchors on the slug when the id points at a different existing record" do
      # Exactly the shape a second import produces: term 3 belongs to one row
      # while the incoming slug belongs to another. Following the id would
      # rename "squatter" to "ai" and collide.
      Category.create!(name: "Squatter", slug: "squatter", wp_term_id: 3)
      Category.create!(name: "AI", slug: "ai")

      result = import

      expect(result[:errors]).to be_empty
      expect(Category.find_by(slug: "squatter")).to be_present
      expect(Category.find_by(slug: "ai")).to be_present
    end

    it "drops the incoming id when a different record already holds it" do
      # Matched by slug, but term 3 belongs to something else — the unique
      # index wins over provenance rather than aborting the import.
      Category.create!(name: "Squatter", slug: "squatter", wp_term_id: 3)
      Category.create!(name: "AI", slug: "ai")

      import

      expect(Category.find_by(slug: "squatter").wp_term_id).to eq(3)
      expect(Category.find_by(slug: "ai").wp_term_id).to be_nil
    end
  end

  describe "re-running the same export" do
    it "updates in place instead of duplicating" do
      import
      counts = { posts: Post.count, media: MediaItem.count, comments: Comment.count,
                 categories: Category.count, redirects: Redirect.count }

      import

      expect(Post.count).to eq(counts[:posts])
      expect(MediaItem.count).to eq(counts[:media])
      expect(Comment.count).to eq(counts[:comments])
      expect(Category.count).to eq(counts[:categories])
      expect(Redirect.count).to eq(counts[:redirects])
    end
  end

  # An attachment id that ended up on the wrong file — an interrupted run, or a
  # fixture imported into the same database — silently breaks every post whose
  # _thumbnail_id points at it. Re-running the export has to be able to heal
  # that, or the only fix is editing rows by hand.
  describe "re-running over a database with a wrong attachment id" do
    let(:cover_key) { "wp-content/uploads/2026/05/qwen3_web_search_result.png" }

    it "corrects an id the file should not have" do
      import
      cover = MediaItem.find_by(key: cover_key)
      cover.update!(wp_attachment_id: 4242)

      import

      expect(cover.reload.wp_attachment_id).to eq(901)
    end

    it "takes the id back from whichever file wrongly holds it" do
      import
      cover = MediaItem.find_by(key: cover_key)
      impostor = MediaItem.where.not(id: cover.id).first
      cover.update!(wp_attachment_id: nil)
      impostor.update!(wp_attachment_id: 901)

      import

      expect(cover.reload.wp_attachment_id).to eq(901)
      expect(impostor.reload.wp_attachment_id).to be_nil
    end

    it "puts back a featured image the wrong id had broken" do
      import
      MediaItem.find_by(key: cover_key).update!(wp_attachment_id: 4242)
      Post.find_by(slug: "local-llm-tool-calls").update!(featured_media_item: nil)

      import

      expect(Post.find_by(slug: "local-llm-tool-calls").featured_media_item&.key).to eq(cover_key)
    end

    it "leaves a correct id alone" do
      import
      before_ids = MediaItem.order(:id).pluck(:id, :wp_attachment_id)

      import

      expect(MediaItem.order(:id).pluck(:id, :wp_attachment_id)).to eq(before_ids)
    end
  end

  describe "the returned summary" do
    it "reports per-kind tallies" do
      result = import

      expect(result[:stats]["posts"]["created"]).to eq(4)
      expect(result[:stats]["categories"]["created"]).to eq(3)
      expect(result[:stats]["comments"]["created"]).to eq(3)
      expect(result[:errors]).to be_empty
    end
  end

  # A real export is years of data from plugins and hand edits. One bad record
  # must cost that record only: it is reported, and everything else imports.
  describe "when part of the export is bad" do
    it "reports a category it cannot save and imports the rest" do
      result = import_export(<<~XML)
        <wp:category><wp:term_id>3</wp:term_id><wp:category_nicename><![CDATA[ai]]></wp:category_nicename><wp:cat_name><![CDATA[AI]]></wp:cat_name></wp:category>
        <wp:category><wp:term_id>4</wp:term_id><wp:category_nicename><![CDATA[Not_A_Slug]]></wp:category_nicename><wp:cat_name><![CDATA[Bad]]></wp:cat_name></wp:category>
        #{post_item(id: 1, slug: 'still-imported')}
      XML

      expect(Category.pluck(:slug)).to eq([ "ai" ])
      expect(result[:stats]["categories"]).to include("created" => 1, "failed" => 1)
      expect(result[:errors]).to contain_exactly(a_string_starting_with("category Not_A_Slug: ActiveRecord::RecordInvalid"))
      expect(Post.pluck(:slug)).to eq([ "still-imported" ])
    end

    it "reports a tag it cannot save and imports the rest" do
      result = import_export(<<~XML)
        <wp:tag><wp:term_id>21</wp:term_id><wp:tag_slug><![CDATA[llm]]></wp:tag_slug><wp:tag_name><![CDATA[LLM]]></wp:tag_name></wp:tag>
        <wp:tag><wp:term_id>22</wp:term_id><wp:tag_slug><![CDATA[Bad Tag]]></wp:tag_slug><wp:tag_name><![CDATA[Bad]]></wp:tag_name></wp:tag>
      XML

      expect(Tag.pluck(:slug)).to eq([ "llm" ])
      expect(result[:stats]["tags"]).to include("created" => 1, "failed" => 1)
      expect(result[:errors]).to contain_exactly(a_string_starting_with("tag Bad Tag:"))
    end

    it "reports a post it cannot save and carries on with the next one" do
      result = import_export(post_item(id: 1, slug: "Bad_Slug") + post_item(id: 2, slug: "good-post"))

      expect(Post.pluck(:slug)).to eq([ "good-post" ])
      expect(result[:stats]["posts"]).to include("created" => 1, "failed" => 1)
      expect(result[:errors]).to contain_exactly(a_string_starting_with("post Bad_Slug: ActiveRecord::RecordInvalid"))
    end

    it "reports a comment it cannot save and keeps the post and its other comments" do
      comments = comment_item(id: 50, content: "") + comment_item(id: 51, content: "Good point.")

      result = import_export(post_item(id: 1, slug: "commented", comments: comments))

      expect(Post.find_by(slug: "commented").comments.pluck(:content)).to eq([ "Good point." ])
      expect(result[:stats]["comments"]).to include("created" => 1, "failed" => 1)
      expect(result[:errors]).to contain_exactly(a_string_starting_with("comment 50 on commented:"))
    end

    it "reports an attachment it cannot register and still imports the posts" do
      allow(MediaItem).to receive(:find_or_initialize_by).and_raise(ActiveRecord::StatementInvalid, "disk I/O error")

      result = import_export(
        attachment_item(id: 900, url: "https://techandfi.com/wp-content/uploads/2026/05/photo.png") +
        post_item(id: 1, slug: "text-only")
      )

      expect(result[:stats]["media"]).to include("failed" => 1)
      expect(result[:errors]).to contain_exactly(
        "attachment https://techandfi.com/wp-content/uploads/2026/05/photo.png: ActiveRecord::StatementInvalid disk I/O error"
      )
      expect(Post.pluck(:slug)).to eq([ "text-only" ])
    end

    it "skips the redirect for an old permalink it cannot parse, and imports the post" do
      result = import_export(post_item(id: 1, slug: "odd-link", link: "https://techandfi.com/2016/12/has a space/"))

      expect(Post.pluck(:slug)).to eq([ "odd-link" ])
      expect(Redirect.count).to eq(0)
      expect(result[:errors]).to be_empty
    end

    it "reports a redirect it cannot save without failing the post" do
      allow(Redirect).to receive(:find_or_initialize_by).and_raise(ActiveRecord::RecordNotUnique, "UNIQUE constraint failed")

      result = import_export(post_item(id: 1, slug: "moved", link: "https://techandfi.com/2016/12/moved/"))

      expect(Post.pluck(:slug)).to eq([ "moved" ])
      expect(result[:stats]["posts"]).to include("created" => 1)
      expect(result[:errors]).to contain_exactly(a_string_starting_with("redirect for moved: ActiveRecord::RecordNotUnique"))
    end
  end
end
