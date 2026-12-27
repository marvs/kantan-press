require "rails_helper"

RSpec.describe Posts::Autosave do
  let(:user) { create(:user) }
  let(:topic) { create(:category) }
  let(:record) do
    create(:post, title: "Saved", slug: "saved", content: "<p>One.</p>\n<p>Two.</p>", excerpt: nil, published_at: Time.utc(2026, 5, 20, 9, 30, 15),
                  categories: [ topic ], tags: [ create(:tag, name: "Ruby"), create(:tag, name: "AI") ])
  end

  def autosave(post: record, page_token: "this tab", seen: nil, **attributes)
    described_class.call(user: user, post: post, attributes: attributes, page_token: page_token, seen: seen)
  end

  it "keeps what was typed, and never changes the post" do
    expect { autosave(title: "Typed", content: "<p>Typed.</p>") }.not_to change { Post.find(record.id).attributes }

    expect(PostAutosave.sole).to have_attributes(user: user, post: record, token: nil,
                                                 fields: { "title" => "Typed", "content" => "<p>Typed.</p>" })
  end

  it "replaces the one from before" do
    autosave(title: "Typed", excerpt: "Typed too.")
    autosave(title: "Typed again")

    expect(PostAutosave.sole.fields).to eq("title" => "Typed again")
  end

  it "keeps one for each author" do
    other = create(:user)
    autosave(title: "Mine")
    described_class.call(user: other, post: record, attributes: { title: "Theirs" }, page_token: "this tab")

    expect(PostAutosave.pluck(:user_id, :fields)).to contain_exactly([ user.id, { "title" => "Mine" } ], [ other.id, { "title" => "Theirs" } ])
  end

  # What stays the same as the post must not come back over a newer save.
  it "keeps only what differs from the saved post" do
    autosave(title: "Saved", slug: "saved", content: "<p>Typed.</p>", excerpt: "", status: "published", post_type: "post",
             published_at: "2026-05-20T09:30:15", featured_media_item_id: "", category_ids: [ "", topic.id.to_s ], tag_names: "AI, Ruby")

    expect(PostAutosave.sole.fields).to eq("content" => "<p>Typed.</p>")
  end

  # A browser sends a line break as two characters, and the post has one.
  it "does not take the browser's line breaks for a change" do
    expect(autosave(content: "<p>One.</p>\r\n<p>Two.</p>")).to be_nil

    expect(PostAutosave.count).to eq(0)
  end

  it "notices each kind of field that changes" do
    other_topic = create(:category)
    image = create(:media_item, :stored)
    { title: "New", slug: "new", content: "", excerpt: "New", status: "draft", post_type: "page", published_at: "2026-05-21T09:30:15",
      featured_media_item_id: image.id.to_s, category_ids: [ "", topic.id.to_s, other_topic.id.to_s ], tag_names: "Ruby" }.each do |name, value|
      autosave(name => value)

      expect(PostAutosave.sole.fields).to eq(name.to_s => value), name.to_s
    end
  end

  it "takes the last topic or tag away as well" do
    autosave(category_ids: [ "" ], tag_names: "")

    expect(PostAutosave.sole.fields).to eq("category_ids" => [ "" ], "tag_names" => "")
  end

  it "goes when everything is as saved again" do
    autosave(title: "Typed")

    expect(autosave(title: "Saved")).to be_nil
    expect(PostAutosave.count).to eq(0)
  end

  # After a refused save, the post in memory holds what was typed.
  it "compares with the post in the database, not with the one it is given" do
    record.title = "Typed"

    expect(autosave(title: "Typed").fields).to eq("title" => "Typed")
  end

  it "remembers which version of the post it started from" do
    opened_at = record.updated_at
    described_class.call(user: user, post: record, attributes: { title: "Typed" }, page_token: "this tab", based_on: opened_at.iso8601(6))

    expect(PostAutosave.sole.based_on).to eq(opened_at)
    expect(PostAutosave.sole).not_to be_outdated
  end

  it "ignores a field that is not one of the form's, and the file, which has a field of its own" do
    autosave(title: "Typed", featured_image: "a file", wp_post_id: "1", author_id: "1")

    expect(PostAutosave.sole.fields).to eq("title" => "Typed")
  end

  describe "for a post that is not created yet" do
    let(:token) { PostAutosave.new_token }

    def autosave_new(token, **attributes) = described_class.call(user: user, token: token, attributes: attributes, page_token: "this tab")

    it "keeps one for each new post, and creates no post" do
      expect { autosave_new(token, title: "First", status: "draft", post_type: "post", category_ids: [ "" ], tag_names: "") }.not_to change(Post, :count)
      autosave_new(PostAutosave.new_token, title: "Second")
      autosave_new(token, title: "First, longer")

      expect(PostAutosave.pluck(:fields)).to contain_exactly({ "title" => "First, longer" }, { "title" => "Second" })
    end

    it "keeps nothing of an empty form" do
      expect(autosave_new(token, title: "", content: "", slug: "", excerpt: "", status: "draft", post_type: "post", published_at: "",
                                 featured_media_item_id: "", category_ids: [ "" ], tag_names: "")).to be_nil
      expect(PostAutosave.count).to eq(0)
    end
  end

  describe "when another page has written one since" do
    let!(:newer) { create(:post_autosave, user: user, post: record, fields: { "title" => "Other tab" }, page_token: "other tab") }

    it "refuses to write over it" do
      expect { autosave(title: "This tab") }.to raise_error(described_class::NewerExists)

      expect(PostAutosave.sole).to have_attributes(fields: { "title" => "Other tab" }, page_token: "other tab")
    end

    it "refuses to take it away when everything here is as saved" do
      expect { autosave(title: "Saved") }.to raise_error(described_class::NewerExists)

      expect(PostAutosave.sole.fields).to eq("title" => "Other tab")
    end

    it "writes over the one that the page opened with, and is the newest then" do
      autosave(title: "This tab", seen: newer.updated_at.iso8601(6))

      expect(PostAutosave.sole).to have_attributes(fields: { "title" => "This tab" }, page_token: "this tab")
    end

    it "is no reason to refuse another author, or another post" do
      described_class.call(user: create(:user), post: record, attributes: { title: "Theirs" }, page_token: "this tab")
      autosave(post: create(:post), title: "Another post")

      expect(PostAutosave.count).to eq(3)
    end
  end

  # The first look finds nothing, and then the other tab is faster.
  it "refuses too when both send the first one at the same moment" do
    calls = 0
    allow(PostAutosave).to receive(:find_or_initialize_by).and_wrap_original do |original, key|
      calls += 1
      original.call(key).tap { create(:post_autosave, user: user, post: record, fields: { "title" => "Other tab" }) if calls == 1 }
    end

    expect { autosave(title: "This tab") }.to raise_error(described_class::NewerExists)

    expect(PostAutosave.sole.fields).to eq("title" => "Other tab")
  end
end
