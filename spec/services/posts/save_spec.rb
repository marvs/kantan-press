require "rails_helper"

RSpec.describe Posts::Save do
  let(:old) { create(:category, name: "Old") }
  let(:new) { create(:category, name: "New") }
  let(:saved) { create(:post, title: "Saved title", categories: [ old ], tags: [ create(:tag, name: "Ruby") ]) }

  def in_database = Post.find(saved.id)

  it "saves the fields, the terms, the typed tags and the image" do
    result = described_class.call(saved, title: "Edited", category_ids: [ new.id ], tag_names: "Ruby, Kamal",
                                         featured_image: uploaded("hero.png", png_bytes))

    expect(result).to be(true)
    expect(in_database).to have_attributes(title: "Edited", categories: [ new ], featured_media_item: MediaItem.last)
    expect(in_database.tags.map(&:name)).to contain_exactly("Ruby", "Kamal")
  end

  it "saves a new post" do
    post = Post.new

    expect(described_class.call(post, title: "New", content: "x", tag_names: "Kamal")).to be(true)
    expect(post.reload.tags.map(&:name)).to eq([ "Kamal" ])
  end

  describe "the autosave of what was typed" do
    let(:autosave) { create(:post_autosave, post: saved) }
    let(:autosaves) { PostAutosave.where(id: autosave) }

    it "goes with a save" do
      others = create(:post_autosave, post: saved)

      expect(described_class.call(saved, { title: "Edited" }, autosaves)).to be(true)
      expect(PostAutosave.all).to eq([ others ])
    end

    it "stays when the save is refused" do
      autosave

      expect(described_class.call(saved, { title: "" }, autosaves)).to be(false)
      expect(PostAutosave.all).to eq([ autosave ])
    end
  end

  # The field has all the tags of the post, so what is not in it goes.
  describe "the tags" do
    def names = in_database.tags.map(&:name)

    it "become the ones in the field" do
      described_class.call(saved, tag_names: "Kamal, Linux")

      expect(names).to contain_exactly("Kamal", "Linux")
      expect(Tag.pluck(:name)).to contain_exactly("Ruby", "Kamal", "Linux")
    end

    it "all go when the field is empty" do
      described_class.call(saved, tag_names: "")

      expect(names).to be_empty
    end

    it "stay when the form did not send the field" do
      described_class.call(saved, title: "Edited")

      expect(names).to eq([ "Ruby" ])
    end

    it "stay when nobody touched the field, even a name that could not be typed there" do
      saved.tags << create(:tag, name: "Money, slowly", slug: "money") << create(:tag, name: "日本", slug: "japan")

      expect(described_class.call(saved, title: "Edited", tag_names: saved.tag_names)).to be(true)
      expect(names).to contain_exactly("Ruby", "Money, slowly", "日本")
    end
  end

  # On a saved post, category_ids= and tags= write at once. Without a
  # transaction, a save that was refused had changed them for readers already.
  shared_examples "a refused save" do |reason, attributes|
    subject(:call) do
      described_class.call(saved, { title: "Edited", category_ids: [ new.id ], tag_names: "Kamal" }.merge(attributes.call(self)))
    end

    it "changes nothing" do
      saved && new

      expect(call).to be(false)
      expect(in_database).to have_attributes(title: "Saved title", categories: [ old ])
      expect(in_database.tags.map(&:name)).to eq([ "Ruby" ])
      expect(Tag.where(name: "Kamal")).to be_empty
    end

    it "says why, and keeps the author's choices for the form to show" do
      call

      expect(saved.errors.full_messages.join).to match(reason)
      expect(saved.category_ids).to eq([ new.id ])
    end
  end

  describe "with no title" do
    include_examples "a refused save", /Title can't be blank/, ->(_) { { title: "" } }
  end

  # Deleted from the library in another tab, while this form still offers it.
  describe "with an image that is not in the library any more" do
    let(:deleted) { create(:media_item, :stored).tap(&:destroy!) }

    include_examples "a refused save", /The featured image is not in the library any more\. Choose another one\./,
                     ->(spec) { { featured_media_item_id: spec.deleted.id.to_s } }
  end

  describe "with an image of a type it does not take" do
    include_examples "a refused save", /Featured image: application\/pdf is not an allowed image type/,
                     ->(spec) { { featured_image: spec.uploaded("a.pdf", "%PDF") } }
  end

  describe "with a tag that has nothing to make an address from" do
    include_examples "a refused save", /The tag “日本” needs/, ->(_) { { tag_names: "Kamal, 日本" } }

    it "names each one, and leaves the picked image unstored" do
      described_class.call(saved, title: "Edited", tag_names: "日本, ☕", featured_image: uploaded("hero.png", png_bytes))

      expect(saved.errors.full_messages).to eq([
        "The tag “日本” needs at least one Latin letter or number. Its web address is made from them.",
        "The tag “☕” needs at least one Latin letter or number. Its web address is made from them."
      ])
      expect(MediaItem.count).to eq(0)
      expect(ObjectStore.current.uploads).to be_empty
    end
  end
end
