require "rails_helper"

# What the post editor shows. posts_spec.rb covers what its form sends, and
# post_previews_spec.rb the Preview button's page.
RSpec.describe "the post editor" do
  let(:page) { Nokogiri::HTML5(response.body) }
  let(:post_form) { page.at_css("#post_content").ancestors("form").first }

  before { @user = sign_in }

  describe "the bar" do
    let(:bar) { page.at_css(".editor-bar") }

    def status = bar.at_css(".status").text
    def view_link = bar.css("a").find { |link| link.text.strip == "View" }

    it "says what readers can see now" do
      {
        create(:post, published_at: Time.utc(2026, 5, 27)) => "Published May 27, 2026",
        create(:post, published_at: Time.utc(2099, 6, 3)) => "Scheduled for June 3, 2099",
        create(:post, :draft, published_at: Time.utc(2026, 2, 14)) => "Draft"
      }.each do |post, text|
        get edit_admin_post_path(post)

        expect(Nokogiri::HTML5(response.body).at_css(".editor-bar .status").text).to eq(text)
      end
    end

    # Not "Not saved yet": "Autosaved 10:42" can stand right under it.
    it "says that a new post is new" do
      get new_admin_post_path

      expect(status).to eq("New post")
      expect(view_link).to be_nil
    end

    it "links to the page only when readers can open it" do
      live, scheduled, draft = create(:post, slug: "live-one"), create(:post, :scheduled), create(:post, :draft)

      get edit_admin_post_path(live)
      expect(view_link.to_h).to include("href" => "/live-one/", "target" => "_blank")

      [ scheduled, draft ].each do |post|
        get edit_admin_post_path(post)
        expect(Nokogiri::HTML5(response.body).css(".editor-bar a").map { |link| link.text.strip }).not_to include("View")
      end
    end

    # The post holds what was typed then. Readers still have what was saved, and
    # a typed slug can be one that no link can be made from.
    it "still tells what is saved after a refused save" do
      post = create(:post, title: "Saved title", slug: "saved-one", published_at: Time.utc(2026, 5, 27))

      patch admin_post_path(post), params: { post: { title: "Edited", status: "draft", slug: "a/b.c", published_at: "2020-01-01T09:00" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(status).to eq("Published May 27, 2026")
      expect(view_link["href"]).to eq("/saved-one/")
      expect(page.at_css("form#delete-post")["data-turbo-confirm"]).to include("Saved title")
    end

    it "names the page for a screen reader, which the title field does not" do
      get new_admin_post_path
      expect(page.at_css("h1").text).to eq("New post")

      get edit_admin_post_path(create(:post))
      expect(response.body).to include(">Edit post</h1>")
    end
  end

  # The field shows a time without its zone, so the line under it says which.
  describe "the publish date" do
    let(:field) { page.at_css("#post_published_at") }
    let(:hint) { page.at_css("##{field["aria-describedby"]}") }

    it "names the time zone that it is in" do
      SiteSetting.set(:time_zone, "Asia/Manila")

      get new_admin_post_path

      expect(hint.text.squish).to eq("Date and time in Manila.")
    end

    it "leads to the setting while nobody has chosen one" do
      get new_admin_post_path

      expect(hint.text.squish).to eq("Date and time in UTC. Choose your time zone in Settings.")
      expect(hint.at_css("a").to_h).to include("href" => admin_settings_path)
    end

    it "takes the server's own setting for a choice" do
      allow(KantanPress::Config).to receive(:setting).and_call_original
      allow(KantanPress::Config).to receive(:setting).with(:time_zone).and_return("America/New_York")

      get new_admin_post_path

      expect(hint.text.squish).to eq("Date and time in New York.")
    end

    # By itself, a browser allows whole minutes from the saved time on. For a post
    # from 14:51:27, it refuses nine o'clock and does not send the form.
    it "takes a time without the seconds of the saved one" do
      get edit_admin_post_path(create(:post, published_at: Time.utc(2026, 5, 27, 14, 51, 27)))

      expect(field.to_h).to include("value" => "2026-05-27T14:51:27", "step" => "any")
    end
  end

  # What post_autosave.js reads from the page, and where it writes.
  describe "what the page tells the autosave script" do
    it "is where to send it, and which version of the post it starts from" do
      post = create(:post)

      get edit_admin_post_path(post)

      expect(post_form["data-autosave-url"]).to eq(admin_post_autosave_path(post_id: post.id, based_on: post.updated_at.iso8601(6), time_zone: "UTC"))
      expect(post_form.to_h).to include("data-autosave-kept" => "[]", "data-autosave-live" => "true")
      expect(post_form["data-autosave-address"]).to be_nil
      expect(page.at_css("[data-autosave-note]").text).to eq("")
      expect(page.at_css("[data-autosave-alert][role=alert]").text).to eq("")
    end

    it "is the address that brings a new post back, too" do
      get new_admin_post_path

      token = page.at_css("[name=autosave]")["value"]
      expect(post_form.to_h).to include("data-autosave-url" => admin_post_autosave_path(token: token, time_zone: "UTC"),
                                        "data-autosave-address" => new_admin_post_path(autosave: token))
      expect(post_form["data-autosave-live"]).to be_nil
    end

    # The next one takes the place of this one, so it has to have them as well.
    it "is what the page opened with that was not saved" do
      post = create(:post, :draft)
      autosave = create(:post_autosave, user: @user, post: post, based_on: 1.hour.ago, fields: { "title" => "Typed", "category_ids" => [ "" ] })

      get edit_admin_post_path(post)

      expect(JSON.parse(post_form["data-autosave-kept"])).to eq(%w[title category_ids])
      expect(post_form["data-autosave-url"]).to include({ based_on: autosave.based_on.iso8601(6) }.to_query)
      # Which one it was: a newer one, from another tab, has another time.
      expect(post_form["data-autosave-url"]).to include({ seen: autosave.updated_at.iso8601(6) }.to_query)
      expect(post_form.at_css("[name=seen]")["value"]).to eq(autosave.updated_at.iso8601(6))
      expect(post_form["data-autosave-live"]).to be_nil
    end

    it "is what was just typed after a refused save" do
      post = create(:post)

      patch admin_post_path(post), params: { post: { title: "", excerpt: "Typed" } }

      expect(JSON.parse(post_form["data-autosave-kept"])).to eq(%w[title excerpt])
    end

    # The script writes there which page this is. A save and a discard from it
    # take only an autosave away that it has seen.
    it "has a place for the name of the page in each form that needs it" do
      post = create(:post)
      create(:post_autosave, user: @user, post: post)

      get edit_admin_post_path(post)

      expect(page.css("[name=page_token]").map { |field| field.ancestors("form").first["id"] || "post form" }).to eq([ "post form", "discard-autosave" ])
      expect(page.css("[name=page_token]").map { |field| field["value"].to_s }).to eq([ "", "" ])
    end

    # Firefox fills in a form again when the page is loaded anew. After a save in
    # another tab that is the older text, and it would pass for a new change.
    it "is what the server says, not what the browser had there before" do
      get edit_admin_post_path(create(:post))

      expect(post_form["autocomplete"]).to eq("off")
    end

    # The block editor's bundle is large. What is typed in the title while it
    # loads has to be kept as well.
    it "comes with a script that does not wait for the block editor" do
      get new_admin_post_path

      scripts = page.css("script[defer]").map { |script| script["src"][%r{/assets/([a-z_-]+?)-\h+\.js}, 1] }
      expect(scripts).to include("post_autosave")
      expect(scripts.index("post_autosave")).to be < scripts.index("react")
    end
  end

  describe "the line about unsaved changes" do
    let(:line) { page.at_css(".unsaved") }
    let(:button) { line.at_css("button") }
    let(:discard) { page.at_css("form##{button["form"]}") }

    def keep(**attributes) = create(:post_autosave, user: @user, updated_at: 5.minutes.ago, **attributes)

    it "says that the editor opened with them, and offers the saved post" do
      post = create(:post, :draft, title: "Half <b>an</b> idea")
      keep(post: post, fields: { "title" => "Typed" })

      get edit_admin_post_path(post)

      expect(line.at_css("span").text.squish).to eq("Unsaved changes, autosaved 5 minutes ago.")
      expect(button.text).to eq("Discard changes")
      expect(discard["action"]).to eq(admin_post_autosave_path(post_id: post.id, seen: PostAutosave.sole.updated_at.iso8601(6)))
      expect(discard.at_css("[name=_method]")["value"]).to eq("delete")
      expect(discard["data-turbo-confirm"]).to eq("Discard the unsaved changes to “Half <b>an</b> idea”? You cannot undo this.")
      # HTML has no form inside a form: the button's own is somewhere else.
      expect(discard.ancestors("form")).to be_empty
    end

    it "says when readers see them" do
      post = create(:post)
      keep(post: post)

      get edit_admin_post_path(post)

      expect(line.at_css("span").text.squish).to eq("Unsaved changes, autosaved 5 minutes ago. Readers see them after you save the post.")
    end

    it "warns when the post was saved elsewhere since" do
      post = create(:post, :draft)
      keep(post: post, based_on: 1.day.ago)

      get edit_admin_post_path(post)

      expect(line.at_css("span").text.squish).to eq("Unsaved changes, autosaved 5 minutes ago. The post has changed since you started them.")
    end

    it "says that a new post is not created yet" do
      token = PostAutosave.new_token
      keep(token: token)

      get new_admin_post_path(autosave: token)

      expect(line.at_css("span").text.squish).to eq("This post is not created yet. It was autosaved 5 minutes ago.")
      expect(button.text).to eq("Discard post")
      expect(discard["action"]).to eq(admin_post_autosave_path(token: token, seen: PostAutosave.sole.updated_at.iso8601(6)))
      expect(discard["data-turbo-confirm"]).to eq("Discard this post? You cannot undo this.")
    end

    # The bar has the time of the next autosave. This older one would disagree.
    it "marks the time, for the script to take out" do
      post = create(:post)
      token = PostAutosave.new_token
      keep(post: post)
      keep(token: token)

      get edit_admin_post_path(post)
      line.at_css("[data-autosave-age]").remove
      expect(line.at_css("span").text.squish).to eq("Unsaved changes. Readers see them after you save the post.")

      get new_admin_post_path(autosave: token)
      new_line = Nokogiri::HTML5(response.body).at_css(".unsaved")
      new_line.at_css("[data-autosave-age]").remove
      expect(new_line.at_css("span").text.squish).to eq("This post is not created yet.")
    end

    it "is not there without any, nor over the reasons of a refused save" do
      post = create(:post)
      get edit_admin_post_path(post)
      expect(page.css(".unsaved button, #discard-autosave")).to be_empty

      patch admin_post_path(post), params: { post: { title: "" } }
      refused = Nokogiri::HTML5(response.body)
      expect(refused.css(".errors").size).to eq(1)
      expect(refused.css(".unsaved button, #discard-autosave")).to be_empty
    end
  end

  # The tab says which post this is, also while its title is empty.
  it "keeps a name in the browser's tab when the title was taken away" do
    post = create(:post)
    create(:post_autosave, user: @user, post: post, fields: { "title" => "" })

    get edit_admin_post_path(post)

    expect(page.title).to eq("Edit post · Kantan Press")
  end

  describe "the title" do
    let(:field) { page.at_css("#post_title") }

    # Long titles were cut off at the right in a one-line field.
    it "is a field that wraps, with the title in it" do
      get edit_admin_post_path(create(:post, title: "A Poor Man's Guide to Handling Application Logic"))

      expect(field.name).to eq("textarea")
      expect(field.text.strip).to eq("A Poor Man's Guide to Handling Application Logic")
      expect(page.at_css("label[for=post_title]").text).to eq("Title")
    end
  end

  describe "the settings panel" do
    let(:toggle) { page.at_css("[data-settings-toggle]") }

    # One class for each layout: beside the text on a wide screen, over it on a
    # narrow one. The server knows the choice, so the page does not jump.
    it "is open beside the text, until the author hides it" do
      get new_admin_post_path

      expect(post_form["class"]).not_to include("is-settings-closed")
      expect(toggle.to_h).to include("aria-expanded" => "true", "aria-controls" => page.at_css(".post-settings")["id"])

      cookies[:post_settings] = "closed"
      get new_admin_post_path

      expect(Nokogiri::HTML5(response.body).at_css("[data-post-form]")["class"]).to include("is-settings-closed")
      expect(Nokogiri::HTML5(response.body).at_css("[data-settings-toggle]")["aria-expanded"]).to eq("false")
    end

    it "opens at any width when the field to correct is in it" do
      cookies[:post_settings] = "closed"

      patch admin_post_path(create(:post)), params: { post: { slug: "Not a slug" } }

      expect(post_form["class"]).to include("is-settings-over")
      expect(post_form["class"]).not_to include("is-settings-closed")
    end

    # On a phone it would cover the empty title.
    it "does not open over the title when that is what is missing" do
      post admin_posts_path, params: { post: { title: "", content: "x" } }

      expect(post_form["class"]).not_to include("is-settings-over")
    end
  end

  describe "the topics" do
    it "are checkboxes in alphabetical order, the post's own checked" do
      stoicism, ai = create(:category, name: "Stoicism"), create(:category, name: "AI")

      get edit_admin_post_path(create(:post, categories: [ stoicism ]))

      boxes = page.css(".topics label")
      expect(boxes.map { |box| box.text.strip }).to eq([ "AI", "Stoicism" ])
      expect(boxes.map { |box| box.at_css("input")["checked"].present? }).to eq([ false, true ])
      expect(boxes.map { |box| box.at_css("input").to_h.slice("name", "value") })
        .to eq([ ai, stoicism ].map { |topic| { "name" => "post[category_ids][]", "value" => topic.id.to_s } })
    end

    it "say so when the site has none" do
      get new_admin_post_path

      expect(page.at_css(".post-settings").text).to include("No topics yet.")
    end
  end

  describe "the tags" do
    let(:field) { page.at_css("#post_tag_names") }
    let(:hint) { page.at_css("#post_tag_names_hint") }

    it "are one field with all of them, and a line with the names in use" do
      ruby, llm = create(:tag, name: "Ruby"), create(:tag, name: "LLM")
      create(:post, tags: [ ruby ])

      get edit_admin_post_path(create(:post, tags: [ ruby, llm ]))

      expect(field["value"]).to eq("LLM, Ruby")
      expect(page.at_css("label[for=post_tag_names]").text).to eq("Tags, separated by commas")
      expect(hint.text).to eq("In use: Ruby, LLM")
      expect(field["aria-describedby"]).to eq(hint["id"])
    end

    it "name the 20 most used at most" do
      create(:post, tags: Array.new(22) { |n| create(:tag, name: format("Tag %02d", n)) })

      get new_admin_post_path

      expect(hint.text.split(", ").size).to eq(20)
    end

    it "have no such line on a site without tags" do
      create(:tag, name: "Nobody")

      get new_admin_post_path

      expect(hint).to be_nil
      expect(field["aria-describedby"]).to be_nil
    end
  end

  describe "the featured image" do
    let(:dialog) { page.at_css("dialog") }

    def choices = dialog.css("input[type=radio]")
    def checked = choices.select { |choice| choice["checked"] }.map { |choice| choice["value"] }

    it "shows the one the post has" do
      image = create(:media_item, :stored)

      get edit_admin_post_path(create(:post, featured_media_item: image))

      expect(page.at_css("[data-image-preview] img")["src"]).to eq(image.url)
      expect(checked).to eq([ image.id.to_s ])
    end

    it "says when there is none" do
      get new_admin_post_path

      expect(page.at_css("[data-image-preview]").text.squish).to eq("No image")
      expect(checked).to eq([ "" ])
    end

    # The radio buttons belong to the post's form, which is why the dialog is in it.
    it "offers the library in a dialog, newest first, with each file name" do
      older = create(:media_item, :stored, filename: "older.jpg", created_at: 2.days.ago)
      newer = create(:media_item, :stored, filename: "newer.jpg", created_at: 1.day.ago)
      create(:media_item, filename: "waiting.jpg")

      get new_admin_post_path

      expect(dialog.ancestors("form").first).to eq(post_form)
      expect(choices.map { |choice| choice["value"] }).to eq([ "", newer.id.to_s, older.id.to_s ])
      expect(choices.map { |choice| choice["name"] }.uniq).to eq([ "post[featured_media_item_id]" ])
      expect(dialog.text).to include("newer.jpg", "older.jpg")
      expect(dialog.text).not_to include("waiting.jpg")
    end

    it "offers no file that is not an image" do
      create(:media_item, :stored, filename: "manual.pdf", content_type: "application/pdf")

      get new_admin_post_path

      expect(choices.map { |choice| choice["value"] }).to eq([ "" ])
      expect(dialog.text).not_to include("manual.pdf")
    end

    # Without a radio button of its own, the form would not say what the image is.
    it "offers the post's own image even when many are newer" do
      stub_const("AdminHelper::IMAGES_TO_CHOOSE_FROM", 1)
      own = create(:media_item, :stored, created_at: 1.year.ago)
      newest = create(:media_item, :stored)

      get edit_admin_post_path(create(:post, featured_media_item: own))

      expect(choices.map { |choice| choice["value"] }).to eq([ "", own.id.to_s, newest.id.to_s ])
      expect(checked).to eq([ own.id.to_s ])
    end

    # media_picker.js fills it in for a file that it has just uploaded.
    it "has an empty option ready for one more image" do
      get new_admin_post_path

      option = page.at_css("template[data-image-option] label.image-option")
      expect(option.at_css("input[type=radio]").to_h).to include("name" => "post[featured_media_item_id]", "value" => "")
      expect(option.css("img, .image-option__name").size).to eq(2)
      expect(option.text.strip).to eq("")
    end

    it "is uploaded with a button that a keyboard reaches" do
      get new_admin_post_path

      file = page.at_css("input[type=file]")
      expect(file.to_h).to include("name" => "post[featured_image]", "accept" => "image/*")
      expect(page.at_css("label[for=#{file["id"]}]").text).to eq("Upload")
    end
  end

  it "offers Delete post only once there is a post to delete" do
    get new_admin_post_path
    expect(response.body).not_to include("Delete post")

    get edit_admin_post_path(create(:post))
    expect(response.body).to include("Delete post")
  end

  it "says how many comments go with the post, before it deletes them" do
    post = create(:post, title: "Tadaima")
    create_list(:comment, 2, post: post)

    get edit_admin_post_path(post)

    expect(page.at_css("form#delete-post")["data-turbo-confirm"]).to eq("Delete “Tadaima” and its 2 comments permanently?")
  end

  it "names the unsaved changes in that question" do
    post = create(:post, title: "Tadaima")
    create(:post_autosave, user: @user, post: post)

    get edit_admin_post_path(post)

    expect(page.at_css("form#delete-post")["data-turbo-confirm"]).to eq("Delete “Tadaima” and its unsaved changes permanently?")
  end
end
