require "rails_helper"

RSpec.describe Post do
  describe "a post that cannot have a slug" do
    def messages(**attributes) = described_class.new(attributes).tap(&:validate).errors.full_messages

    # The slug is made from the title, so without one the title is what to correct.
    it "asks for the title alone when both are blank" do
      expect(messages(title: " ", slug: "")).to eq([ "Title can't be blank" ])
    end

    it "asks for a slug when the title has nothing to make one from" do
      expect(messages(title: "日本", slug: "")).to eq([ "Slug can't be blank" ])
    end

    it "says what a slug looks like only about a slug that is there" do
      expect(messages(title: "Fine", slug: "Not Fine")).to eq([ "Slug must be lowercase words separated by hyphens" ])
    end
  end

  # The body is Gutenberg block markup, so it cannot be searched directly: a
  # reader looking for "image" would match every wp-block-image wrapper rather
  # than the writing. content_plain holds the readable text instead.
  describe "content_plain" do
    it "is set from the body when the post is created" do
      post = create(:post, content: "<!-- wp:paragraph -->\n<p>Kamal deploys the app.</p>\n<!-- /wp:paragraph -->")

      expect(post.content_plain).to eq("Kamal deploys the app.")
    end

    it "keeps block markup out of the text" do
      post = create(:post, content: "<!-- wp:image {\"id\":12} --><figure class=\"wp-block-image\"><img src=\"a.png\"></figure><!-- /wp:image -->")

      expect(post.content_plain).not_to include("wp-block-image", "wp:image")
    end

    it "decodes entities so a search for the readable word matches" do
      post = create(:post, content: "<p>All&#39;s well &amp; good</p>")

      expect(post.content_plain).to eq("All's well & good")
    end

    it "is refreshed when the body changes" do
      post = create(:post, content: "<p>First body.</p>")

      post.update!(content: "<p>Second body.</p>")

      expect(post.content_plain).to eq("Second body.")
    end

    it "is blank when there is no body" do
      post = create(:post, content: nil)

      expect(post.content_plain).to be_blank
    end
  end

  # The words the admin uses for a post. The public pages ask Post.live.
  describe "#live? and #scheduled?" do
    def flags(post) = [ post.live?, post.scheduled? ]

    it "agree with Post.live about what readers can open" do
      expect(flags(create(:post))).to eq([ true, false ])
      expect(flags(create(:post, :scheduled))).to eq([ false, true ])
      expect(flags(create(:post, :draft))).to eq([ false, false ])
      expect(flags(create(:post, :draft, published_at: 1.year.ago))).to eq([ false, false ])

      expect(Post.all.select(&:live?)).to match_array(Post.live)
    end

    it "are both false for a post that has not been written yet" do
      expect(flags(Post.new)).to eq([ false, false ])
    end
  end

  # The editor shows the title in a field that wraps, and such a field can hold
  # a line break. A title is one line everywhere else.
  describe "the title" do
    it "is one line, whatever was pasted into it" do
      expect(Post.new(title: "Local LLM\r\n  Tool Calls\n\nPart 2").title).to eq("Local LLM Tool Calls Part 2")
    end

    it "is otherwise kept as it was typed" do
      expect(Post.new(title: "Two  spaces ").title).to eq("Two  spaces ")
    end
  end

  # The editor has all the tags of a post in one field.
  describe "the tags as one line" do
    let(:ruby) { create(:tag, name: "Ruby") }
    let(:kamal) { create(:tag, name: "kamal") }
    let(:post) { create(:post, tags: [ ruby, kamal ]) }

    it "names them in order" do
      expect(post.tag_names).to eq("kamal, Ruby")
      expect(Post.new.tag_names).to eq("")
    end

    it "reads a line back into tags, the post's own first" do
      create(:tag, name: "ruby", slug: "ruby-2")

      expect(post.tags_named("RUBY, Linux").map { |tag| [ tag.id, tag.name ] }).to eq([ [ ruby.id, "Ruby" ], [ nil, "Linux" ] ])
    end

    # Only an import can bring a comma: in the field, it ends a name.
    it "gives the same tags back for the post's own line, even with a comma in a name" do
      post = create(:post, tags: [ create(:tag, name: "Money, slowly"), ruby ])

      expect(post.tags_named(" #{post.tag_names} ")).to match_array(post.tags)
    end
  end
end
