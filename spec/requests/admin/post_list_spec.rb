require "rails_helper"

# The Posts page. posts_spec.rb covers what its buttons do to a post.
RSpec.describe "the admin's list of posts" do
  let(:page) { Nokogiri::HTML5(response.body) }

  def rows = page.css("table tbody tr")
  def titles = rows.map { |row| row.at_css("th a").text }
  def row_of(post) = rows.find { |row| row.at_css("th a")["href"] == edit_admin_post_path(post) }
  def tabs = page.css(".tabs a").map { |tab| tab.text }

  before { @user = sign_in }

  describe "the tabs" do
    before do
      create_list(:post, 2)
      create(:post, :draft)
    end

    it "count every post, whichever tab is open" do
      [ admin_posts_path, admin_posts_path(status: "draft") ].each do |path|
        get path

        expect(Nokogiri::HTML5(response.body).css(".tabs a").map(&:text)).to eq([ "All 3", "Published 2", "Drafts 1" ])
      end
    end

    it "mark the open one" do
      { admin_posts_path => "All 3", admin_posts_path(status: "published") => "Published 2",
        admin_posts_path(status: "draft") => "Drafts 1", admin_posts_path(status: "bogus") => "All 3" }.each do |path, tab|
        get path

        expect(Nokogiri::HTML5(response.body).css(".tabs [aria-current]").map(&:text)).to eq([ tab ]), path
      end
    end
  end

  describe "a row" do
    it "shows the picture, the topics, the status and the date of a published post" do
      image = create(:media_item, :stored)
      post = create(:post, title: "Ripe Olive", slug: "ripe-olive", published_at: Time.utc(2025, 11, 25),
                           categories: [ create(:category, name: "Stoicism"), create(:category, name: "Thoughts") ],
                           featured_media_item: image)

      get admin_posts_path

      row = row_of(post)
      expect(row.at_css("img")["src"]).to eq(image.url)
      expect(row.text.squish).to include("Ripe Olive", "/ripe-olive", "Stoicism, Thoughts", "Published", "November 25, 2025")
    end

    # The picture repeats nothing a screen reader needs: the title is beside it.
    it "leaves a plain box where a post has no picture that can show" do
      post = create(:post, featured_media_item: create(:media_item))

      get admin_posts_path

      expect(row_of(post).css("img")).to be_empty
      expect(row_of(post).at_css(".thumb")["aria-hidden"]).to eq("true")
    end

    it "marks a page, which the site shows outside its lists" do
      about = create(:post, :page, title: "About")
      post = create(:post)

      get admin_posts_path

      expect(row_of(about).at_css(".tag")&.text).to eq("Page")
      expect(row_of(post).css(".tag")).to be_empty
    end

    it "says when the author has unsaved changes, and shows the saved post" do
      live, draft, other = create(:post, title: "Live"), create(:post, :draft, title: "Draft"), create(:post, title: "Other")
      [ live, draft ].each { |post| create(:post_autosave, user: @user, post: post, fields: { "title" => "Typed" }) }
      create(:post_autosave, user: create(:user), post: other)

      get admin_posts_path

      expect([ live, draft, other ].map { |post| row_of(post).css(".tag").map(&:text) }).to eq([ [ "Unsaved changes" ], [ "Unsaved changes" ], [] ])
      expect(titles).to contain_exactly("Live", "Draft", "Other")
    end

    # An imported draft brings the date WordPress stored for it, but nobody has
    # published it.
    it "says a draft is not published yet, even with a date stored" do
      draft = create(:post, :draft, published_at: Time.utc(2026, 2, 14))

      get admin_posts_path

      expect(row_of(draft).text).to include("Draft", "Not yet")
      expect(row_of(draft).text).not_to include("February")
    end

    it "calls a published post with a date to come scheduled" do
      travel_to Time.utc(2026, 5, 1) do
        post = create(:post, published_at: Time.utc(2026, 5, 9))

        get admin_posts_path

        expect(row_of(post).text).to include("Scheduled", "May 9, 2026")
        expect(row_of(post).text).not_to include("Published")
      end
    end
  end

  describe "the actions in a row" do
    def actions(post) = row_of(post).at_css(".row-actions")
    def menu(post) = actions(post).at_css("[popover]")
    def labels(node) = node.css("a, button").map { |item| item.text.strip }

    it "puts View first on a post that readers can open" do
      post = create(:post, slug: "live-one", title: "Live one")

      get admin_posts_path

      view = actions(post).at_css("> a")
      expect(view.to_h).to include("href" => "/live-one/", "target" => "_blank", "aria-label" => "View Live one")
      expect(labels(menu(post))).to eq([ "Edit post", "Unpublish", "Delete post" ])
    end

    it "puts Publish first on a draft" do
      draft = create(:post, :draft, title: "Half done")

      get admin_posts_path

      expect(actions(draft).at_css("> form")["action"]).to eq(publish_admin_post_path(draft))
      expect(actions(draft).at_css("> form button").to_h).to include("aria-label" => "Publish Half done")
      expect(labels(menu(draft))).to eq([ "Edit post", "Delete post" ])
    end

    # Publish would take the text that was last saved, not the one last typed.
    it "puts Edit post first on a draft with unsaved changes" do
      draft = create(:post, :draft, title: "Half done")
      create(:post_autosave, user: @user, post: draft)

      get admin_posts_path

      edit = actions(draft).at_css("> a")
      expect(edit.text).to eq("Edit post")
      expect(edit.to_h).to include("href" => edit_admin_post_path(draft), "aria-label" => "Edit post Half done")
      expect(actions(draft).css("> form")).to be_empty
      expect(labels(menu(draft))).to eq([ "Delete post" ])
    end

    # Publishing it only schedules it, so the button says that.
    it "puts Schedule first on a draft with a date to come" do
      draft = create(:post, :draft, title: "For June", published_at: 1.month.from_now)

      get admin_posts_path

      expect(actions(draft).at_css("> form")["action"]).to eq(publish_admin_post_path(draft))
      expect(actions(draft).at_css("> form button").text).to eq("Schedule")
      expect(actions(draft).at_css("> form button")["aria-label"]).to eq("Schedule For June")
    end

    # The site answers 404 for it until its date comes.
    it "offers no View on a scheduled post" do
      post = create(:post, :scheduled)

      get admin_posts_path

      expect(actions(post).element_children.map(&:name)).to eq(%w[button div])
      expect(labels(menu(post))).to eq([ "Edit post", "Unpublish", "Delete post" ])
    end

    it "opens each row's own menu, from a button that names the post" do
      posts = create_list(:post, 2)

      get admin_posts_path

      buttons = posts.map { |post| actions(post).at_css("button[popovertarget]") }
      expect(buttons.map { |button| button["popovertarget"] }).to eq(posts.map { |post| menu(post)["id"] })
      expect(buttons.map { |button| button["aria-label"] }).to eq(posts.map { |post| "More actions for #{post.title}" })
      expect(posts.map { |post| menu(post)["id"] }.uniq.size).to eq(2)
    end

    it "asks before it deletes, and names the post" do
      post = create(:post, title: "Tadaima")

      get admin_posts_path

      form = menu(post).css("form").last
      expect(form["data-turbo-confirm"]).to eq("Delete “Tadaima” permanently?")
      expect(form.at_css("[name=_method]")["value"]).to eq("delete")
    end

    # They are deleted with the post, those in the Trash as well.
    it "counts the comments in that question" do
      one, three = create(:post, title: "One"), create(:post, title: "Three")
      create(:comment, post: one)
      create_list(:comment, 2, post: three)
      create(:comment, post: three, trashed_at: 1.day.ago)

      get admin_posts_path

      expect([ one, three ].map { |post| menu(post).css("form").last["data-turbo-confirm"] })
        .to eq([ "Delete “One” and its 1 comment permanently?", "Delete “Three” and its 3 comments permanently?" ])
    end

    it "names the unsaved changes in that question" do
      one, two = create(:post, title: "One"), create(:post, title: "Two")
      [ one, two ].each { |post| create(:post_autosave, user: @user, post: post) }
      create_list(:comment, 2, post: two)

      get admin_posts_path

      expect([ one, two ].map { |post| menu(post).css("form").last["data-turbo-confirm"] })
        .to eq([ "Delete “One” and its unsaved changes permanently?", "Delete “Two”, its unsaved changes, and its 2 comments permanently?" ])
    end

    # A deleted post cannot be returned to with redirect_back: from the editor,
    # that would be the page of a post that is gone.
    it "comes back from a delete to the same tab, search and page" do
      stub_const("Admin::PostsController::PER_PAGE", 1)
      create(:post, :draft, title: "Newer note", created_at: 1.day.ago)
      older = create(:post, :draft, title: "Older note", created_at: 2.days.ago)
      create(:post, :draft, title: "Oldest note", created_at: 3.days.ago)
      here = { status: "draft", q: "note", page: 2 }

      get admin_posts_path(here)
      delete menu(older).css("form").last["action"]

      expect(response).to redirect_to(admin_posts_path(here))
      expect(flash[:notice]).to eq("Post deleted.")
    end

    it "goes to the whole list after a delete in the editor" do
      delete admin_post_path(create(:post))

      expect(response).to redirect_to(admin_posts_path)
    end

    # Turbo leaves the editor in two steps: it fetches the list, finds that the
    # stylesheets differ, and loads it again in full. The first used the notice up.
    it "still says so on the second load that Turbo makes after the editor" do
      post = create(:post)

      delete admin_post_path(post)
      get admin_posts_path, headers: { "X-Turbo-Request-Id" => "1", "Referer" => edit_admin_post_url(post) }
      get admin_posts_path
      expect(response.body).to include("Post deleted.")

      get admin_posts_path
      expect(response.body).not_to include("Post deleted.")
    end

    # The way in has two steps as well.
    it "still says why it opened the editor on the second load that Turbo makes" do
      draft = create(:post, :draft)
      create(:post_autosave, user: @user, post: draft)

      patch publish_admin_post_path(draft)
      get edit_admin_post_path(draft), headers: { "X-Turbo-Request-Id" => "1", "Referer" => admin_posts_url }
      get edit_admin_post_path(draft)
      expect(response.body).to include("Save or discard them, then publish it.")

      get edit_admin_post_path(draft)
      expect(response.body).not_to include("Save or discard them")
    end

    it "says so once after a save in the editor, which stays where it is" do
      post = create(:post)

      patch admin_post_path(post), params: { post: { title: "Edited" } }
      get edit_admin_post_path(post), headers: { "X-Turbo-Request-Id" => "1", "Referer" => edit_admin_post_url(post) }
      expect(response.body).to include("Post saved.")

      get edit_admin_post_path(post)
      expect(response.body).not_to include("Post saved.")
    end

    it "says so once after a delete in the list" do
      delete admin_post_path(create(:post))
      get admin_posts_path, headers: { "X-Turbo-Request-Id" => "1", "Referer" => admin_posts_url }
      expect(response.body).to include("Post deleted.")

      get admin_posts_path
      expect(response.body).not_to include("Post deleted.")
    end
  end

  describe "the drafts to go on with" do
    def cards = page.css(".drafts a")

    it "are the three edited last, with where each one stopped" do
      travel_to Time.utc(2026, 5, 20, 12) do
        create(:post, :draft, title: "Fourth", updated_at: 9.days.ago)
        create(:post, :draft, title: "Third", content: "", updated_at: 8.days.ago)
        create(:post, :draft, title: "Second", content: "<p>One word more.</p>", updated_at: 1.day.ago)
        first = create(:post, :draft, title: "First", updated_at: 2.hours.ago,
                                      content: "<!-- wp:paragraph -->\n<p>A backup nobody restored is a hope. It has a cron job.</p>\n<!-- /wp:paragraph -->")
        create(:post, title: "Published")

        get admin_posts_path

        expect(cards.map { |card| card.css("span").map(&:text) }).to eq([
          [ "First", "A backup nobody restored is a hope.", "12 words, edited about 2 hours ago" ],
          [ "Second", "One word more.", "3 words, edited yesterday" ],
          [ "Third", "No text yet.", "0 words, edited last week" ]
        ])
        expect(cards.first["href"]).to eq(edit_admin_post_path(first))
      end
    end

    it "stay on the front of the list: not in a filter, a search or a later page" do
      stub_const("Admin::PostsController::PER_PAGE", 1)
      create_list(:post, 2, :draft, title: "A draft")

      get admin_posts_path
      expect(cards).not_to be_empty

      [ { status: "draft" }, { q: "draft" }, { page: 2 } ].each do |params|
        get admin_posts_path(params)

        expect(Nokogiri::HTML5(response.body).css(".drafts")).to be_empty, params.inspect
      end
    end

    it "are also what was typed and not saved, with a way back to each" do
      travel_to Time.utc(2026, 5, 20, 12) do
        token = PostAutosave.new_token
        live = create(:post, title: "Live", content: "<p>Saved.</p>", updated_at: 1.year.ago)
        create(:post_autosave, user: @user, post: live, fields: { "content" => "<p>Three words more. And some.</p>" }, updated_at: 5.minutes.ago)
        create(:post_autosave, user: @user, token: token, fields: { "excerpt" => "No title and no text yet." }, updated_at: 1.day.ago)

        get admin_posts_path

        expect(cards.map { |card| card.css("span").map(&:text) }).to eq([
          [ "Live", "Three words more.", "5 words, autosaved 5 minutes ago" ],
          [ "Untitled", "No text yet.", "0 words, autosaved yesterday" ]
        ])
        expect(cards.map { |card| card["href"] }).to eq([ edit_admin_post_path(live), new_admin_post_path(autosave: token) ])
      end
    end

    it "are not there when nothing is a draft" do
      create(:post)

      get admin_posts_path

      expect(page.css(".drafts")).to be_empty
    end
  end

  describe "the title search" do
    it "reads % and _ as text, not as wildcards" do
      create(:post, title: "100% done")
      create(:post, title: "snake_case", slug: "snake-case")
      create(:post, title: "Plain")

      { "%" => "100% done", "_" => "snake_case" }.each do |query, title|
        get admin_posts_path(q: query)

        expect(Nokogiri::HTML5(response.body).css("tbody th a").map(&:text)).to eq([ title ])
      end
    end

    it "stays inside the open tab, and keeps what was typed" do
      create(:post, title: "Kamal live")
      create(:post, :draft, title: "Kamal draft")

      get admin_posts_path(q: "kamal", status: "draft")

      expect(titles).to eq([ "Kamal draft" ])
      expect(page.at_css("input[name=q]")["value"]).to eq("kamal")
      expect(page.at_css("input[name=status]")["value"]).to eq("draft")
    end

    it "says when no title matches, and leads back" do
      create(:post, title: "Tadaima")

      get admin_posts_path(q: "<b>kamal</b>", status: "draft")

      expect(page.at_css(".empty").text.squish).to eq("No titles match “<b>kamal</b>”. Clear search")
      expect(page.at_css(".empty a")["href"]).to eq(admin_posts_path(status: "draft"))
    end

    it "survives a hand-made address" do
      create(:post, title: "Tadaima")

      get "#{admin_posts_path}?q[]=x&status[]=draft&page[]=2"

      expect(response).to have_http_status(:ok)
      expect(titles).to eq([ "Tadaima" ])
    end
  end

  describe "with nothing in it" do
    it "offers the two ways to start" do
      get admin_posts_path

      expect(page.at_css(".empty").css("a").map { |link| link["href"] }).to eq([ new_admin_post_path, new_admin_import_path ])
    end

    it "says a tab is empty when others are not" do
      create(:post)

      get admin_posts_path(status: "draft")

      expect(page.at_css(".empty").text.squish).to eq("No drafts.")
    end
  end

  describe "pages" do
    before do
      stub_const("Admin::PostsController::PER_PAGE", 2)
      { "Newest" => 1, "Middle" => 2, "Oldest" => 3 }.each { |title, days| create(:post, title: title, published_at: days.days.ago) }
    end

    it "splits the list, newest first" do
      get admin_posts_path
      expect(titles).to eq(%w[Newest Middle])
      expect(page.at_css(".pager").text.squish).to eq("Page 1 of 2 Older")

      get admin_posts_path(page: 2)
      expect(response.body).to include("Oldest", "Page 2 of 2")
      expect(response.body).not_to include("Middle")
    end

    it "keeps the tab and the search in the links" do
      get admin_posts_path(status: "published", q: "e")

      expect(page.at_css(".pager a")["href"]).to eq(admin_posts_path(status: "published", q: "e", page: 2))
    end

    it "sends a page past the last to the last one" do
      get admin_posts_path(status: "published", page: 9)
      expect(response).to redirect_to(admin_posts_path(status: "published", page: 2))

      get admin_posts_path(q: "Newest", page: "9" * 40)
      expect(response).to redirect_to(admin_posts_path(q: "Newest"))
    end

    # One query for each table, however many rows there are.
    it "does not ask the database again for each row" do
      def queries
        count = 0
        counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_posts_path }
        count
      end

      stub_const("Admin::PostsController::PER_PAGE", 50)
      queries
      few = queries
      5.times do
        post = create(:post, categories: [ create(:category) ], featured_media_item: create(:media_item, :stored))
        create(:post_autosave, user: @user, post: post, fields: { "category_ids" => [ create(:category).id.to_s ] })
      end

      # Topics, pictures and the posts with unsaved changes: a query each, once
      # there are any.
      expect(queries).to eq(few + 3)
    end
  end
end
