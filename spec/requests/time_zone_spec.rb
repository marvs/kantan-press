require "rails_helper"

# The owner chooses it under Admin → Settings. Every date on a page is in that
# zone. settings_spec.rb covers the field, and post_editor_spec.rb the editor.
RSpec.describe "the site's time zone" do
  # Half past one on New Year's Day in Manila. In UTC, the old year has six and a
  # half hours to go.
  let(:new_year) { Time.utc(2025, 12, 31, 17, 30) }

  before { create(:post, title: "First of the year", slug: "first", published_at: new_year) }

  def page = Nokogiri::HTML5(response.body)
  def dates = page.css("main time").map { |date| [ date.text.strip, date["datetime"][0, 10] ] }.uniq
  def choose(name) = SiteSetting.set(:time_zone, name)

  { "the theme" => true, "the ERB views" => false }.each do |way, has_theme|
    describe "for readers, through #{way}" do
      before { allow(Theme).to receive(:selection).and_return(nil) unless has_theme }

      it "is in the date of a post, and of a comment on it" do
        create(:comment, post: Post.sole, published_at: new_year)

        get "/first/"
        expect(dates).to eq([ [ "December 31, 2025", "2025-12-31" ] ])

        choose "Asia/Manila"
        get "/first/"
        expect(dates).to eq([ [ "January 1, 2026", "2026-01-01" ] ])
      end

      it "is in the dates of a list" do
        choose "Asia/Manila"

        get "/"

        expect(dates).to eq([ [ "January 1, 2026", "2026-01-01" ] ])
      end

      # WordPress makes these addresses from its own local date.
      it "decides the month that a post is listed in" do
        choose "Asia/Manila"

        get "/2026/01/"
        expect(response.body).to include("First of the year")

        get "/2025/12/"
        expect(response.body).not_to include("First of the year")
      end
    end
  end

  # A reader sees none of these. One zone for all of them compares best.
  it "leaves what only a machine reads in UTC" do
    choose "Asia/Manila"

    get "/first/"
    head = page.at_css("head")
    expect(head.at_css("meta[property='article:published_time']")["content"]).to eq("2025-12-31T17:30:00Z")
    expect(JSON.parse(head.at_css("script[type='application/ld+json']").text)["datePublished"]).to eq("2025-12-31T17:30:00Z")

    get "/sitemap.xml"
    expect(response.body).to include("<lastmod>#{Post.sole.updated_at.utc.iso8601}</lastmod>")
  end

  it "gives a feed reader the same moment" do
    choose "Asia/Manila"

    get "/feed"

    expect(Time.iso8601(Nokogiri::XML(response.body).at_css("entry published").text)).to eq(new_year)
  end

  # A thread of the server takes the next request too, and jobs.
  it "ends with the request" do
    choose "Asia/Manila"

    get "/first/"

    expect(Time.zone.name).to eq("UTC")
  end

  describe "for the admin" do
    before do
      sign_in
      choose "Asia/Manila"
    end

    it "is in the lists and in the editor" do
      create(:comment, post: Post.sole, published_at: new_year)

      get admin_posts_path
      expect(page.at_css("td.cell-date").text.squish).to eq("January 1, 2026")

      get admin_comments_path(status: "approved")
      expect(page.at_css(".comment").text).to include("January 1, 2026")

      get edit_admin_post_path(Post.sole)
      expect(page.at_css(".editor-bar .status").text).to eq("Published January 1, 2026")
      expect(page.at_css("#post_published_at")["value"]).to eq("2026-01-01T01:30:00")
    end

    it "is in the notice about a post that is still to come" do
      Post.sole.update!(status: :draft, published_at: Time.utc(2099, 12, 31, 17, 30))

      patch publish_admin_post_path(Post.sole)

      expect(flash[:notice]).to eq("Post scheduled for January 1, 2100.")
    end

    # The address has the month, as in WordPress.
    it "decides the month that an upload is stored under" do
      travel_to new_year

      post upload_admin_media_items_path, params: { file: rack_upload("photo.png", png_bytes) }

      expect(MediaItem.sole.key).to eq("wp-content/uploads/2026/01/photo.png")
    end

    it "is in the time that the settings page tells" do
      travel_to Time.utc(2026, 12, 28, 9, 43)

      get admin_settings_path

      expect(page.at_css("#settings_time_zone_note").text).to end_with("It is now 5:43 PM on December 28 in Manila.")
    end
  end

  # The field in the editor has a date and a time, and no zone: "2027-01-04T09:00".
  describe "a publish time that the author types" do
    let(:record) { Post.sole }

    def field = page.at_css("#post_published_at")["value"]
    def form = page.at_css("form[data-post-form]")

    # What the open page sends along and does not show.
    def hidden = form.css("> [type=hidden]").to_h { |input| [ input["name"], input["value"].to_s ] }

    # What post_autosave.js sends.
    def autosave(published_at)
      put form["data-autosave-url"], params: { post: { published_at: published_at }, page_token: "tab" },
          headers: { "Accept" => "application/json" }
    end

    before do
      sign_in
      choose "Asia/Manila"
    end

    it "is a time in that zone, and the post goes live then" do
      get edit_admin_post_path(record)
      patch admin_post_path(record), params: { **hidden, post: { published_at: "2027-01-04T09:00" } }

      expect(record.reload.published_at).to eq(Time.utc(2027, 1, 4, 1))

      travel_to Time.utc(2027, 1, 4, 0, 59)
      get "/first/"
      expect(response).to have_http_status(:not_found)

      travel_to Time.utc(2027, 1, 4, 1)
      get "/first/"
      expect(response).to have_http_status(:ok)
    end

    it "is that time in the preview too" do
      get new_admin_post_path
      post admin_post_preview_path, params: { **hidden, post: { title: "Typed", published_at: "2026-01-01T00:30" } }

      expect(dates).to eq([ [ "January 1, 2026", "2026-01-01" ] ])
    end

    # An owner chooses another zone while the editor is open in a second tab. The
    # page there still shows the time in the old one.
    describe "on a page from before the owner chose another zone" do
      before do
        choose "UTC"
        get edit_admin_post_path(record)
        choose "Asia/Manila"
      end

      it "leaves the post where it was when nobody touched the time" do
        expect(field).to eq("2025-12-31T17:30:00")

        patch admin_post_path(record), params: { **hidden, post: { title: "Another title", published_at: field } }

        expect(record.reload).to have_attributes(title: "Another title", published_at: new_year)
      end

      it "is no change for the autosave, which would move the post later" do
        autosave(field)

        expect(response.parsed_body).to eq("kept" => false)
      end

      it "stays the same moment in an autosave" do
        autosave("2027-01-04T09:00")

        get edit_admin_post_path(record)
        expect(field).to eq("2027-01-04T17:00:00")

        choose "America/New_York"
        get edit_admin_post_path(record)
        expect(field).to eq("2027-01-04T04:00:00")
      end
    end

    # The page tells its autosave by the time it was written: PostAutosave.known_to.
    it "does not get in the way of the autosave that the page opened with" do
      get edit_admin_post_path(record)
      autosave("2027-01-04T09:00")

      get edit_admin_post_path(record)
      sent = hidden
      expect(sent.slice("based_on", "seen").values).to all(end_with("Z"))

      put form["data-autosave-url"], params: { post: { published_at: "2027-01-04T10:00" }, page_token: "the next page" },
          headers: { "Accept" => "application/json" }
      expect(response).to have_http_status(:ok)

      patch admin_post_path(record), params: { **sent, page_token: "the next page", post: { published_at: "2027-01-04T10:00" } }
      expect(PostAutosave.count).to eq(0)
      expect(record.reload.published_at).to eq(Time.utc(2027, 1, 4, 2))
    end

    # An editor that was open while the app was deployed has no such field, and it
    # shows UTC. Its autosave would move the post by itself.
    it "is in UTC on a page from before the app had time zones" do
      put admin_post_autosave_path(post_id: record.id), params: { post: { published_at: "2025-12-31T17:30" }, page_token: "tab" },
          headers: { "Accept" => "application/json" }
      expect(response.parsed_body).to eq("kept" => false)

      patch admin_post_path(record), params: { post: { published_at: "2025-12-31T17:30" } }
      expect(record.reload.published_at).to eq(new_year)
    end

    # Only a hand-made request sends these.
    it "is in UTC when the form names a zone that does not exist" do
      [ "Asia/Nowhere", "", [ "Asia/Manila" ], { name: "Asia/Manila" } ].each do |name|
        patch admin_post_path(record), params: { time_zone: name, post: { published_at: "2027-01-04T09:00" } }

        expect(record.reload.published_at).to eq(Time.utc(2027, 1, 4, 9))
      end
    end

    it "is no time when the field is empty, or has something else in it" do
      [ "", "2027-13-45T99:99", "in december", rack_upload("photo.png", png_bytes) ].each do |nonsense|
        patch admin_post_path(record), params: { post: { status: "draft", published_at: nonsense } }

        expect(response).to redirect_to(edit_admin_post_path(record))
        expect(record.reload.published_at).to be_nil
      end
    end
  end
end
