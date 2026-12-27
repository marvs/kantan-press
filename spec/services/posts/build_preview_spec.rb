require "rails_helper"

RSpec.describe Posts::BuildPreview do
  let(:author) { create(:user, display_name: "Ana") }

  def preview(saved_post: nil, **attributes)
    described_class.call(attributes: attributes, author: author, saved_post: saved_post)
  end

  # Every row of every table, so a write anywhere shows up, whatever it was to.
  def database
    connection = ActiveRecord::Base.connection
    connection.tables.sort.to_h { |table| [ table, connection.select_all("SELECT * FROM #{connection.quote_table_name(table)}").to_a ] }
  end

  describe "the text" do
    it "carries what the form sent" do
      post = preview(title: "Draft title", content: "<p>Body.</p>", excerpt: "Short.", slug: "my-slug",
                     post_type: "page", published_at: "2026-05-09T10:30")

      expect(post).to have_attributes(title: "Draft title", content: "<p>Body.</p>", excerpt: "Short.",
                                      slug: "my-slug", published_at: Time.zone.local(2026, 5, 9, 10, 30))
      expect(post).to be_type_page
    end

    it "shows the form's text over the saved post's" do
      saved = create(:post, title: "Saved title", content: "<p>Saved.</p>")

      expect(preview(saved_post: saved, title: "Edited", content: "<p>Edited.</p>"))
        .to have_attributes(title: "Edited", content: "<p>Edited.</p>", slug: saved.slug)
    end

    it "calls a post with no title Untitled" do
      expect(preview(title: "  ", content: "x").title).to eq("Untitled")
    end
  end

  # A page cannot render without a slug: every link to the post is built from it.
  describe "the slug" do
    it "comes from the title while the field is empty" do
      expect(preview(title: "A Brand New Post", slug: "").slug).to eq("a-brand-new-post")
    end

    it "comes from the title when the typed one could not be saved" do
      expect(preview(title: "A Post", slug: "../Not a slug.html").slug).to eq("a-post")
    end

    it "has a stand-in when the title has nothing usable in it either" do
      expect(preview(title: "日本", slug: "").slug).to eq("preview")
    end
  end

  describe "the publish date" do
    it "is now while the field is empty, which is what publishing would set" do
      freeze_time do
        expect(preview(title: "A post", published_at: "").published_at).to eq(Time.current)
      end
    end
  end

  describe "the author" do
    it "is the person writing, on a new post" do
      expect(preview(title: "A post").author).to eq(author)
    end

    it "stays the saved post's author, whoever is editing" do
      writer = create(:user)

      expect(preview(saved_post: create(:post, author: writer), title: "A post").author).to eq(writer)
    end

    it "stays empty on an imported post that has none" do
      expect(preview(saved_post: create(:post, author: nil), title: "A post").author).to be_nil
    end
  end

  describe "categories and tags" do
    it "shows the ones in the form" do
      category, tag = create(:category), create(:tag)

      post = preview(title: "A post", category_ids: [ "", category.id.to_s ], tag_names: tag.name)

      expect(post.categories).to eq([ category ])
      expect(post.tags).to eq([ tag ])
    end

    it "shows none when the form cleared those of the saved post" do
      saved = create(:post, categories: [ create(:category) ], tags: [ create(:tag) ])

      post = preview(saved_post: saved, title: "A post", category_ids: [ "" ], tag_names: "")

      expect(post.categories).to be_empty
      expect(post.tags).to be_empty
    end

    it "shows those of the saved post when the form did not send the fields" do
      saved = create(:post, categories: [ create(:category) ], tags: [ create(:tag) ])

      expect(preview(saved_post: saved, title: "A post")).to have_attributes(categories: saved.categories, tags: saved.tags)
      expect(preview(title: "A post")).to have_attributes(categories: [], tags: [])
    end

    it "shows the tags of the saved post as they are when nobody touched the field" do
      saved = create(:post, tags: [ create(:tag, name: "Money, slowly", slug: "money") ])

      expect(preview(saved_post: saved, title: "A post", tag_names: saved.tag_names).tags).to eq(saved.tags)
    end

    it "ignores a category deleted since the form was opened" do
      expect(preview(title: "A post", category_ids: [ "0" ]).categories).to be_empty
    end

    it "shows typed tags without creating them, and reuses the ones that exist" do
      create(:tag, name: "Ruby")

      post = preview(title: "A post", tag_names: "ruby, Local LLMs, , 日本")

      expect(post.tags.map(&:name)).to eq([ "Ruby", "Local LLMs" ])
      expect(post.tags.map(&:slug)).to eq(%w[ruby local-llms])
      expect(Tag.count).to eq(1)
    end
  end

  it "shows a typed tag that exists under a slug of its own" do
    japan = create(:tag, name: "日本", slug: "japan")

    expect(preview(title: "A post", tag_names: "日本").tags).to eq([ japan ])
  end

  describe "the featured image" do
    let(:item) { create(:media_item, :stored) }

    it "is the one chosen from the library" do
      expect(preview(title: "A post", featured_media_item_id: item.id.to_s).featured_media_item).to eq(item)
    end

    it "is none when None was chosen" do
      saved = create(:post, featured_media_item: item)

      expect(preview(saved_post: saved, title: "A post", featured_media_item_id: "").featured_media_item).to be_nil
    end

    # The picker lists the 300 newest images. When the post's own image is older
    # no radio button is checked, the browser sends no field, and a save leaves
    # the image alone. So must the preview.
    it "stays the saved one when the form did not send the field" do
      saved = create(:post, featured_media_item: item)

      expect(preview(saved_post: saved, title: "A post").featured_media_item).to eq(item)
    end

    it "is the file picked from the computer, carried inside the page" do
      image = preview(title: "A post", featured_media_item_id: item.id.to_s,
                      featured_image: uploaded("hero.png", png_bytes)).featured_media_item

      expect(image).to be_stored
      expect(image.url).to eq("data:image/png;base64,#{[ png_bytes ].pack("m0")}")
    end

    it "stays the library one when the picked file would be refused" do
      [ uploaded("notes.pdf", "%PDF"), "hero.png" ].each do |refused|
        post = preview(title: "A post", featured_media_item_id: item.id.to_s, featured_image: refused)

        expect(post.featured_media_item).to eq(item)
      end
    end
  end

  # Not an edge case: on a saved post, category_ids= and tags= write at once,
  # with no call to save.
  it "writes nothing, to the database or the object store" do
    saved = create(:post, author: author, categories: [ create(:category) ], tags: [ create(:tag) ],
                          featured_media_item: create(:media_item, :stored))
    other = create(:category)
    before = database

    post = preview(saved_post: saved, title: "Edited", content: "<p>Edited.</p>", category_ids: [ other.id.to_s ],
                   tag_names: "Brand new", featured_image: uploaded("hero.png", png_bytes))

    expect(post.categories).to eq([ other ])
    expect(database).to eq(before)
    expect(ObjectStore.current.uploads).to be_empty
  end

  it "returns a post that cannot be saved by mistake" do
    expect { preview(title: "A post", status: "draft").save! }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
