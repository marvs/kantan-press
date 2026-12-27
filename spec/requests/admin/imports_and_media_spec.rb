require "rails_helper"

RSpec.describe "Admin::Imports" do
  # Uploads go to a throwaway directory. Pointing this at the real
  # storage/imports and cleaning up afterwards would delete exports the
  # developer had actually uploaded.
  let(:upload_dir) { Rails.root.join("tmp/spec-imports-#{SecureRandom.hex(4)}") }

  before do
    stub_const("Admin::ImportsController::UPLOAD_DIR", upload_dir)
    sign_in
  end

  let(:fixture) { Rails.root.join("spec/fixtures/wordpress/techandfi_sample.xml") }

  def upload
    Rack::Test::UploadedFile.new(fixture, "text/xml")
  end

  it "queues an import and stores the uploaded export" do
    expect {
      post admin_imports_path, params: { file: upload }
    }.to change(Import, :count).by(1)

    import = Import.last
    expect(import).to be_pending
    expect(File.exist?(import.source_path)).to be(true)
    expect(Wordpress::ImportJob).to have_been_enqueued.with(import.id)
  end

  it "rejects a submission with no file" do
    expect { post admin_imports_path }.not_to change(Import, :count)

    expect(response).to redirect_to(new_admin_import_path)
  end

  it "runs the import end to end through the job" do
    post admin_imports_path, params: { file: upload }
    perform_enqueued_jobs(only: Wordpress::ImportJob)

    import = Import.last.reload
    expect(import).to be_completed
    expect(import.stats["posts"]["created"]).to eq(4)
    expect(Post.count).to eq(4)
  end

  it "shows the summary once finished" do
    post admin_imports_path, params: { file: upload }
    perform_enqueued_jobs(only: Wordpress::ImportJob)

    get admin_import_path(Import.last)

    expect(response.body).to include("Completed")
  end

  # A hand-made POST can send a plain string where the form sends a file.
  it "rejects a file field that is not a file" do
    expect { post admin_imports_path, params: { file: "not-a-file.xml" } }.not_to change(Import, :count)

    expect(response).to redirect_to(new_admin_import_path)
  end

  it "keeps only a safe basename of the uploaded filename" do
    post admin_imports_path, params: {
      file: Rack::Test::UploadedFile.new(fixture, "text/xml", original_filename: "../../my export (1).xml")
    }

    stored = Pathname.new(Import.last.source_path)
    expect(stored.dirname).to eq(upload_dir)
    expect(stored.basename.to_s).to match(/\A\d+-my_export__1_\.xml\z/)
  end

  def page = Nokogiri::HTML5(response.body)
  def main_text = page.at_css("main").text.squish

  # The section with this heading: what it says of each thing.
  def facts(heading)
    section = page.css("main section").find { |each| each.at_css("h2").text == heading }
    section.css("dl > div").to_h { |fact| [ fact.at_css("dt").text.squish, fact.at_css("dd").text.squish ] }
  end

  describe "GET /admin/imports" do
    def rows = page.css("tbody tr").map { |row| row.css("th, td").map { |cell| cell.text.squish } }

    it "lists past imports, newest first, with what each one added" do
      travel_to Time.utc(2026, 5, 20, 12)
      create_import(filename: "first.xml", status: :completed, started_at: 2.weeks.ago, created_at: 2.weeks.ago,
                    stats: { "tags" => { "created" => 0, "existing" => 2 }, "posts" => { "created" => 4 } })
      create_import(filename: "second.xml", status: :running, started_at: 5.minutes.ago)

      get admin_imports_path

      expect(rows).to eq([ [ "second.xml", "Not yet", "Running", "5 minutes ago" ], [ "first.xml", "4 posts", "Completed", "May 6, 2026" ] ])
      expect(page.css("tbody a").map { |link| link["href"] }).to eq(Import.recent.map { |import| admin_import_path(import) })
    end

    it "says so when a re-run added nothing new" do
      create_import(status: :completed, started_at: 1.day.ago, stats: { "posts" => { "existing" => 4 } })

      get admin_imports_path

      expect(rows.first[1]).to eq("Nothing new")
    end

    # The notice after an upload says queued too.
    it "calls an import that waits for its turn queued" do
      create_import(status: :pending)

      get admin_imports_path

      expect(rows.first).to eq([ "export.xml", "Not yet", "Queued", "Not yet" ])
    end

    it "does not promise anything of a failed one" do
      create_import(status: :failed, started_at: 1.day.ago)

      get admin_imports_path

      expect(rows.first).to eq([ "export.xml", "Nothing", "Failed", "yesterday" ])
    end

    it "points at the upload form when nothing has been imported" do
      get admin_imports_path

      expect(page.at_css(".empty").text.squish).to eq("Nothing imported yet. Import a WordPress export")
      expect(page.at_css(".empty a")["href"]).to eq(new_admin_import_path)
    end
  end

  describe "GET /admin/imports/new" do
    it "shows the upload form, and where the file comes from" do
      get new_admin_import_path

      form = page.at_css("main form[action='#{admin_imports_path}']")
      expect(form.at_css("input[type=file]").to_h).to include("name" => "file", "required" => "required")
      expect(form.css("[type=submit]").map { |button| button["value"] }).to eq([ "Start import" ])
      expect(form.text.squish).to include("In WordPress, open Tools, then Export. Choose All content and download the file.")
    end

    it "says where the images go" do
      allow(KantanPress::Config).to receive_messages(storage_backend: :s3, media_base_url: "https://cdn.example.com", legacy_site_url: nil)

      get new_admin_import_path

      expect(facts("Where images go")).to eq(
        "Copied from" => "The site in the export file", "Stored" => "In S3 storage", "Addresses start with" => "https://cdn.example.com"
      )
      expect(page.css(".errors")).to be_empty
    end

    # Without it, the importer has nothing to point the images at.
    it "warns before the upload when images would get no address" do
      allow(KantanPress::Config).to receive_messages(storage_backend: :s3, media_base_url: nil)

      get new_admin_import_path

      expect(page.at_css(".errors").text.squish).to start_with("Set KANTAN_MEDIA_BASE_URL on the server before you import.")
      expect(facts("Where images go")["Addresses start with"]).to eq("Not set")
    end
  end

  describe "GET /admin/imports/:id" do
    # WordPress says categories and attachments. The admin says topics and files.
    it "says what a finished import did, in the admin's own words" do
      import = create_import(filename: "techandfi.xml", status: :completed, started_at: 5.seconds.ago, finished_at: Time.current, stats: {
        "categories" => { "updated" => 9 }, "media" => { "created" => 227, "enqueued" => 227, "existing" => 60, "failed" => 1 },
        "posts" => { "created" => 151, "updated" => 3, "skipped" => 12 }, "comments" => { "skipped" => 2 }
      })

      get admin_import_path(import)

      expect(page.at_css("h1").text).to eq("techandfi.xml")
      expect(page.at_css(".page-head__note").text.squish).to eq("Completed Started less than a minute ago, finished in 5 seconds.")
      expect(facts("Imported")).to eq(
        "Posts" => "151 new, 3 updated", "Files" => "227 new, 60 already there, 1 failed",
        "Comments" => "Nothing new", "Topics" => "9 updated"
      )
      expect(page.css("h2").map(&:text)).not_to include("Errors")
    end

    it "counts the downloads, each with a link to its files" do
      create_list(:media_item, 2, :stored)
      create(:media_item, status: :failed)

      get admin_import_path(create_import(status: :completed))

      expect(facts("Downloads")).to eq("Stored" => "2 files", "Pending" => "0 files", "Failed" => "1 file")
      expect(page.css("dd a").map { |link| link["href"] })
        .to eq(%w[stored pending failed].map { |status| admin_media_items_path(status: status) })
    end

    # It used to say to run bin/jobs, which crashes in development: there the
    # server runs the jobs itself and there are no Solid Queue tables.
    it "says a queued import will start on its own" do
      get admin_import_path(create_import(status: :pending))

      expect(main_text).to include("Queued", "It starts in the background. Reload this page to see how it went.")
      expect(response.body).not_to include("bin/jobs")
    end

    it "shows a running import as running" do
      get admin_import_path(create_import(status: :running, started_at: Time.current))

      expect(main_text).to include("Running", "Reload this page to see how it went.")
    end

    it "shows the error log of a failed import" do
      import = create_import(status: :failed, error_log: "Nokogiri::XML::SyntaxError: bad export",
                             started_at: 3.seconds.ago, finished_at: Time.current)

      get admin_import_path(import)

      expect(main_text).to include("Failed", "Errors", "Nokogiri::XML::SyntaxError: bad export", "No totals were recorded.",
                                   "The first line says what stopped it. You can import again: nothing is added twice.")
      expect(main_text).not_to include("Queued")
    end

    # A file that is no export fails at once.
    it "does not say that an import took 0 seconds" do
      get admin_import_path(create_import(status: :failed, started_at: 0.02.seconds.ago, finished_at: Time.current))

      expect(main_text).to include("finished in less than a second.")
    end
  end

  def create_import(**attributes)
    Import.create!({ filename: "export.xml", source_path: upload_dir.join("export.xml").to_s }.merge(attributes))
  end

  after do
    FileUtils.rm_rf(upload_dir)
  end
end

RSpec.describe "Admin::MediaItems" do
  before { sign_in }

  def page = Nokogiri::HTML5(response.body)
  def cards = page.css(".media-grid a")
  def names = cards.map { |card| card.at_css(".media-card__name").text }
  def item(file, *traits, **attributes) = create(:media_item, *traits, key: "wp-content/uploads/#{file}", **attributes)

  describe "the tabs" do
    before do
      item("2026/05/kept.png", :stored)
      item("2026/05/broken.png", :failed)
      item("2026/05/waiting.png")
    end

    it "count every file, whichever tab is open" do
      [ admin_media_items_path, admin_media_items_path(status: "failed") ].each do |path|
        get path

        expect(page.css(".tabs a").map(&:text)).to eq([ "All 3", "Stored 1", "Pending 1", "Failed 1" ]), path
      end
    end

    it "show the files they name, and mark the open one" do
      { nil => [ "All 3", 3 ], "stored" => [ "Stored 1", 1 ], "pending" => [ "Pending 1", 1 ], "failed" => [ "Failed 1", 1 ],
        "bogus" => [ "All 3", 3 ] }.each do |status, (tab, size)|
        get admin_media_items_path(status: status)

        expect(page.css(".tabs [aria-current]").map(&:text)).to eq([ tab ]), status.inspect
        expect(cards.size).to eq(size), status.inspect
      end

      get admin_media_items_path(status: "failed")
      expect(names).to eq([ "broken.png" ])
    end
  end

  describe "a file in the grid" do
    it "shows the picture, the name, the dimensions and the month, and opens its own page" do
      photo = item("2025/11/photo.png", :stored, width: 1549, height: 1037)

      get admin_media_items_path

      expect(cards.sole["href"]).to eq(admin_media_item_path(photo))
      expect(cards.sole.at_css("img")["src"]).to eq(photo.url)
      expect(cards.sole.text.squish).to eq("photo.png 1549 × 1037, November 2025")
    end

    it "shows the month alone where the dimensions are not known" do
      item("2025/11/photo.png", :stored)

      get admin_media_items_path

      expect(cards.sole.text.squish).to eq("photo.png November 2025")
    end

    # The link has the file name, which is all the picture could add.
    it "leaves the picture out for a screen reader" do
      item("2025/11/photo.png", :stored, alt_text: "A gate")

      get admin_media_items_path

      expect(cards.sole.at_css("img")["alt"]).to eq("")
    end

    it "says why there is no picture" do
      item("2026/05/waiting.png")
      item("2026/04/broken.png", :failed)
      item("2026/03/paper.pdf", :stored, content_type: "application/pdf")

      get admin_media_items_path

      expect(cards.map { |card| card.at_css(".media-card__picture").text.squish }).to eq([ "Waiting to download", "Download failed", "PDF" ])
      expect(page.css(".media-grid img")).to be_empty
    end
  end

  describe "a tab with nothing in it" do
    it "says so, and offers the next step where there is one" do
      get admin_media_items_path

      expect(page.at_css(".empty").text.squish).to eq("No media yet. Upload an image while you write a post, or import a WordPress export.")
      expect(page.css(".empty a").map { |link| link["href"] }).to eq([ new_admin_post_path, new_admin_import_path ])

      { "stored" => "Nothing is stored yet.", "pending" => "Nothing is waiting to download.",
        "failed" => "No download has failed." }.each do |status, text|
        get admin_media_items_path(status: status)

        expect(page.at_css(".empty").text.squish).to eq(text)
      end
    end
  end

  describe "pages" do
    before { stub_const("Admin::MediaItemsController::PER_PAGE", 2) }

    it "splits the grid, newest month first, tab kept" do
      item("2024/01/oldest.png", :stored)
      item("2026/05/newest.png", :stored)
      item("2025/01/middle.png", :stored)

      get admin_media_items_path(status: "stored")

      expect(names).to eq([ "newest.png", "middle.png" ])
      expect(page.css(".pager a").map { |link| link["href"] }).to eq([ admin_media_items_path(status: "stored", page: 2) ])

      get admin_media_items_path(status: "stored", page: 2)

      expect(names).to eq([ "oldest.png" ])
      # The page of a file knows the way back.
      expect(cards.sole["href"]).to eq(admin_media_item_path(MediaItem.last(3).first, page: 2, status: "stored"))
    end

    it "sends a page past the last to the last page" do
      get admin_media_items_path(status: "stored", page: 4)

      expect(response).to redirect_to(admin_media_items_path(status: "stored"))
    end
  end

  describe "the page of one file" do
    it "shows the picture and what is known about it" do
      photo = item("2025/11/photo.png", :stored, width: 1549, height: 1037, byte_size: 152_738, alt_text: "A gate")
      create(:post, title: "Tadaima", featured_media_item: photo)

      get admin_media_item_path(photo, page: 2, status: "stored")

      expect(page.at_css("h1").text).to eq("photo.png")
      expect(page.at_css("main img").to_h).to include("src" => photo.url, "alt" => "A gate")
      facts = page.css("dt").to_h { |term| [ term.text, term.next_element.text.squish ] }
      expect(facts).to eq("Address" => photo.url, "Type" => "image/png", "Size" => "149 KB", "Dimensions" => "1549 × 1037",
                          "Alt text" => "A gate", "Added" => "November 2025", "Featured image of" => "Tadaima")
      expect(page.at_css(".page-head a")["href"]).to eq(admin_media_items_path(page: 2, status: "stored"))
      expect(page.css("main button").map(&:text)).to eq([ "Delete" ])
    end

    it "leaves out what is not known" do
      get admin_media_item_path(item("2025/11/photo.png", :stored, byte_size: nil, content_type: nil))

      expect(page.css("dt").map(&:text)).to eq([ "Address", "Added" ])
    end

    # An address in the file, such as a javascript: one, is text here, not a link.
    it "says that a download failed, from where and why, and offers to retry" do
      broken = item("2025/11/photo.png", :failed, source_url: "javascript:alert(1)", fetch_error: "<b>404</b> Not Found")

      get admin_media_item_path(broken)

      expect(page.at_css(".errors").text.squish).to eq("Download failed. <b>404</b> Not Found")
      facts = page.css("dt").to_h { |term| [ term.text, term.next_element ] }
      expect(facts.fetch("Downloads from").text).to eq("javascript:alert(1)")
      expect(facts.fetch("Downloads from").css("a")).to be_empty
      expect(facts.keys).not_to include("Address")
      expect(page.css("main button").map(&:text)).to eq([ "Retry download", "Delete" ])
      expect(page.css("main img")).to be_empty
    end

    it "asks before Delete, and says what the posts lose" do
      get admin_media_item_path(item("2025/11/photo.png", :stored))

      expect(page.at_css("[data-turbo-confirm]")["data-turbo-confirm"])
        .to eq("Delete “photo.png” permanently? Posts that show it lose the image.")
    end
  end

  describe "DELETE /admin/media_items/:id" do
    # A pending row was never uploaded, so there is nothing in the store to
    # remove.
    it "does not touch the store when deleting an image that was never stored" do
      item = create(:media_item)
      allow(ObjectStore.current).to receive(:delete)

      delete admin_media_item_path(item)

      expect(ObjectStore.current).not_to have_received(:delete)
      expect(MediaItem.exists?(item.id)).to be(false)
    end

    it "clears a deleted image from the post that featured it" do
      item = create(:media_item, :stored)
      post_record = create(:post, featured_media_item: item)

      delete admin_media_item_path(item)

      expect(post_record.reload.featured_media_item_id).to be_nil
    end

    it "removes the object from storage when deleting a stored image" do
      item = create(:media_item, :stored)
      ObjectStore.current.upload(key: item.key, io: StringIO.new("data"), content_type: "image/png")

      delete admin_media_item_path(item)

      expect(ObjectStore.current.exist?(item.key)).to be(false)
      expect(MediaItem.find_by(id: item.id)).to be_nil
    end

    it "returns to the tab and page the file was on, and names it" do
      photo = item("2025/11/photo.png", :failed)

      delete admin_media_item_path(photo, status: "failed", page: 2)

      expect(response).to redirect_to(admin_media_items_path(status: "failed", page: 2))
      expect(flash[:notice]).to eq("photo.png deleted.")
    end
  end

  describe "a failed download" do
    it "is queued again, and the page of the file stays open" do
      broken = item("2025/11/photo.png", :failed)

      post retry_fetch_admin_media_item_path(broken)

      expect(broken.reload).to be_pending
      expect(broken.fetch_error).to be_nil
      expect(Wordpress::FetchMediaJob).to have_been_enqueued.with(broken.id)
      expect(response).to redirect_to(admin_media_item_path(broken))
      expect(flash[:notice]).to eq("Retrying the download of photo.png.")
    end

    it "is queued again with all the others at once" do
      create_list(:media_item, 3, :failed)
      create(:media_item, :stored)

      get admin_media_items_path
      expect(page.at_css(".page-head button").text).to eq("Retry 3 failed")

      post retry_all_failed_admin_media_items_path

      expect(MediaItem.failed.count).to eq(0)
      expect(Wordpress::FetchMediaJob).to have_been_enqueued.exactly(3).times
      expect(flash[:notice]).to eq("Retrying 3 downloads.")
    end

    it "is not offered when nothing failed" do
      create(:media_item)

      get admin_media_items_path

      expect(page.css(".page-head button")).to be_empty
    end
  end
end
