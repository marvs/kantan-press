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

  describe "GET /admin/imports" do
    it "lists past imports with what each one created" do
      create_import(filename: "techandfi.xml", status: :completed,
                    stats: { "posts" => { "created" => 4 }, "tags" => { "created" => 0, "existing" => 2 } })

      get admin_imports_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("techandfi.xml", "Completed", "4 posts")
      expect(response.body).not_to include("0 tags")
    end

    it "says so when a re-run created nothing new" do
      create_import(status: :completed, stats: { "posts" => { "existing" => 4 } })

      get admin_imports_path

      expect(response.body).to include("nothing new")
    end

    it "points at the upload form when nothing has been imported" do
      get admin_imports_path

      expect(response.body).to include("Nothing imported yet")
    end
  end

  describe "GET /admin/imports/new" do
    it "shows the upload form" do
      get new_admin_import_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Start import", %(type="file"))
    end
  end

  describe "GET /admin/imports/:id" do
    # It used to say to run bin/jobs, which crashes in development: there the
    # server runs the jobs itself and there are no Solid Queue tables.
    it "says a queued import will start on its own" do
      get admin_import_path(create_import(status: :pending))

      expect(response.body).to include("Queued", "starts in the background")
      expect(response.body).not_to include("bin/jobs")
    end

    it "shows a running import as running" do
      get admin_import_path(create_import(status: :running, started_at: Time.current))

      expect(response.body).to include("Running")
    end

    it "shows the error log of a failed import" do
      import = create_import(status: :failed, error_log: "Nokogiri::XML::SyntaxError: bad export",
                             started_at: 3.seconds.ago, finished_at: Time.current)

      get admin_import_path(import)

      expect(response.body).to include("Failed", "Errors", "Nokogiri::XML::SyntaxError: bad export", "finished in")
      expect(response.body).not_to include("Queued")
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

  it "shows fetch progress broken down by status" do
    create(:media_item, :stored)
    create(:media_item, :failed)
    create(:media_item)

    get admin_media_items_path

    expect(response.body).to include("Stored", "Failed", "Pending")
  end

  it "filters the list by status" do
    create(:media_item, :stored, key: "wp-content/uploads/2026/05/kept.png")
    create(:media_item, :failed, key: "wp-content/uploads/2026/05/broken.png")

    get admin_media_items_path(status: "failed")

    expect(response.body).to include("broken.png")
    expect(response.body).not_to include("kept.png")
  end

  it "ignores a status filter it does not know" do
    create(:media_item, :stored, key: "wp-content/uploads/2026/05/kept.png")

    get admin_media_items_path(status: "bogus")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("kept.png")
  end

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

  it "re-queues a single failed image" do
    item = create(:media_item, :failed)

    post retry_fetch_admin_media_item_path(item)

    expect(item.reload).to be_pending
    expect(item.fetch_error).to be_nil
    expect(Wordpress::FetchMediaJob).to have_been_enqueued.with(item.id)
  end

  it "re-queues every failed image at once" do
    create_list(:media_item, 3, :failed)
    create(:media_item, :stored)

    post retry_all_failed_admin_media_items_path

    expect(MediaItem.failed.count).to eq(0)
    expect(Wordpress::FetchMediaJob).to have_been_enqueued.exactly(3).times
  end

  it "removes the object from storage when deleting a stored image" do
    item = create(:media_item, :stored)
    ObjectStore.current.upload(key: item.key, io: StringIO.new("data"), content_type: "image/png")

    delete admin_media_item_path(item)

    expect(ObjectStore.current.exist?(item.key)).to be(false)
    expect(MediaItem.find_by(id: item.id)).to be_nil
  end
end
