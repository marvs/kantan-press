require "rails_helper"

RSpec.describe PostAutosave do
  let(:user) { create(:user) }
  let(:record) { create(:post) }

  # Two tabs send at the same moment, and both find no row yet.
  it "is one for each author and post, and one for each author and new post" do
    create(:post_autosave, user: user, post: record)
    create(:post_autosave, user: user, token: "a" * 24)

    expect { create(:post_autosave, user: user, post: record) }.to raise_error(ActiveRecord::RecordNotUnique)
    expect { create(:post_autosave, user: user, token: "a" * 24) }.to raise_error(ActiveRecord::RecordNotUnique)

    # Another author, another post and another new post each have their own.
    create(:post_autosave, user: create(:user), post: record)
    create(:post_autosave, user: user, post: create(:post))
    create(:post_autosave, user: user, token: "b" * 24)
  end

  it "belongs to a post or to a new post, never to both and never to neither" do
    [ { post: record, token: "a" * 24 }, { post: nil, token: nil } ].each do |attributes|
      autosave = build(:post_autosave, user: user, **attributes)

      expect(autosave).not_to be_valid, attributes.keys.inspect
      expect { autosave.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid)
    end
  end

  it "makes a token that stands in an address as it is" do
    token = described_class.new_token

    expect(token).to eq(CGI.escape(token))
    expect(build(:post_autosave, user: user, token: token)).to be_valid
    expect(described_class.new_token).not_to eq(token)
  end

  it "takes no other token, which would be a hand-made one" do
    [ "", "short", "a b" * 8, "<script>" * 3, "a" * 5000 ].each do |token|
      expect(build(:post_autosave, user: user, token: token)).not_to be_valid, token[0, 20]
    end
  end

  it "goes with its post, and with its author" do
    create(:post_autosave, user: user, post: record)
    expect { record.destroy! }.to change(described_class, :count).by(-1)

    create(:post_autosave, user: user, token: "a" * 24)
    expect { user.destroy! }.to change(described_class, :count).by(-1)
  end

  # The same post is open in two tabs, or on a laptop and a phone.
  describe ".known_to" do
    let!(:autosave) { create(:post_autosave, user: user, post: record, page_token: "laptop") }
    let(:seen) { autosave.updated_at.iso8601(6) }

    it "finds the one that the page wrote, or that it opened with" do
      expect(described_class.known_to(page_token: "laptop", seen: nil)).to eq([ autosave ])
      expect(described_class.known_to(page_token: "phone", seen: seen)).to eq([ autosave ])
    end

    it "does not find one that another page has written since" do
      travel 1.minute
      expect(described_class.known_to(page_token: "phone", seen: nil)).to be_empty

      before = seen
      autosave.update!(fields: { "title" => "Typed on" })
      expect(described_class.known_to(page_token: "phone", seen: before)).to be_empty
    end

    it "finds none for what no page sends" do
      autosave.update_columns(page_token: nil)

      [ [ nil, nil ], [ "", "" ], [ "x", "yesterday" ], [ "x", "<b>" ] ].each do |page_token, time|
        expect(described_class.known_to(page_token: page_token, seen: time)).to be_empty, [ page_token, time ].inspect
      end
    end
  end

  describe "#apply_to" do
    let(:topic) { create(:category) }
    let(:image) { create(:media_item, :stored) }

    it "puts what was typed in the post, in memory" do
      record.update!(categories: [ create(:category) ], tags: [ create(:tag, name: "Ruby") ])
      autosave = create(:post_autosave, user: user, post: record, fields: {
        "title" => "Typed", "content" => "<p>Typed.</p>", "slug" => "typed", "excerpt" => "Short.", "status" => "draft",
        "post_type" => "page", "published_at" => "2026-05-20T09:30", "featured_media_item_id" => image.id.to_s,
        "category_ids" => [ "", topic.id.to_s ], "tag_names" => "Ruby, Rails"
      })

      autosave.apply_to(record)

      expect(record).to have_attributes(title: "Typed", content: "<p>Typed.</p>", slug: "typed", excerpt: "Short.", status: "draft",
                                        post_type: "page", published_at: Time.utc(2026, 5, 20, 9, 30), featured_media_item: image)
      expect(record.category_ids).to eq([ topic.id ])
      expect(autosave.tag_names).to eq("Ruby, Rails")
    end

    # category_ids= writes to the database at once on a saved post, so opening
    # the editor would have changed the post for readers.
    it "changes nothing in the database, and the post cannot be saved by accident" do
      old_topic = create(:category)
      record.update!(categories: [ old_topic ])
      before = Post.find(record.id).attributes

      create(:post_autosave, user: user, post: record, fields: { "title" => "Typed", "category_ids" => [ topic.id.to_s ] }).apply_to(record)

      expect(Post.find(record.id).attributes).to eq(before)
      expect(Post.find(record.id).categories).to eq([ old_topic ])
      expect { record.save }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "leaves alone what was not typed" do
      record.update!(categories: [ topic ], excerpt: "Saved.")

      create(:post_autosave, user: user, post: record, fields: { "title" => "Typed" }).apply_to(record)

      expect(record).to have_attributes(title: "Typed", excerpt: "Saved.", content: a_string_including("Body text."), categories: [ topic ])
    end

    it "leaves out a topic that was deleted in the meantime" do
      create(:post_autosave, user: user, post: record, fields: { "category_ids" => [ topic.id.to_s, "999999" ] }).apply_to(record)

      expect(record.category_ids).to eq([ topic.id ])
    end

    # The editor would show "No image", and a save would keep the one that the
    # post has.
    it "leaves out an image that was deleted in the meantime" do
      record.update!(featured_media_item: image)
      deleted = create(:media_item, :stored).tap(&:destroy!)

      create(:post_autosave, user: user, post: record, fields: { "title" => "Typed", "featured_media_item_id" => deleted.id.to_s }).apply_to(record)

      expect(record).to have_attributes(title: "Typed", featured_media_item: image, featured_media_item_id: image.id)
    end

    it "takes the image away when that was the change" do
      record.update!(featured_media_item: image)

      create(:post_autosave, user: user, post: record, fields: { "featured_media_item_id" => "" }).apply_to(record)

      expect(record).to have_attributes(featured_media_item: nil, featured_media_item_id: nil)
    end

    it "fills a new post in the same way" do
      new_post = Post.new
      create(:post_autosave, user: user, token: "a" * 24, fields: { "title" => "Typed", "category_ids" => [ topic.id.to_s ] }).apply_to(new_post)

      expect(new_post).to have_attributes(title: "Typed", category_ids: [ topic.id ])
      expect(new_post).to be_new_record
    end
  end

  describe "#outdated?" do
    it "is true once someone has saved the post after the author opened it" do
      autosave = create(:post_autosave, user: user, post: record, based_on: record.updated_at)
      expect(autosave).not_to be_outdated

      travel 1.minute
      record.update!(title: "Changed by someone else")

      expect(autosave.reload).to be_outdated
    end

    it "is false for a post that is not created yet" do
      expect(create(:post_autosave, user: user, token: "a" * 24)).not_to be_outdated
    end
  end
end
