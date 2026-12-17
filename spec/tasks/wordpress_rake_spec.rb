require "rails_helper"

RSpec.describe "wordpress rake tasks" do
  let(:fixture) { Rails.root.join("spec/fixtures/wordpress/techandfi_sample.xml").to_s }

  # What development runs on. Only the check for it is under test, so a spec
  # using this must not enqueue anything: the job would run on another thread.
  def use_async_adapter
    allow(ActiveJob::Base).to receive(:queue_adapter).and_return(ActiveJob::QueueAdapters::AsyncAdapter.new)
  end

  describe "wordpress:import" do
    it "explains its usage when no path is given" do
      run = run_task("wordpress:import")

      expect(run.aborted).to include("usage: rake wordpress:import[path/to/export.xml]")
    end

    it "refuses a path that does not exist" do
      run = run_task("wordpress:import", "/nonexistent/export.xml")

      expect(run.aborted).to eq("no such file: /nonexistent/export.xml")
    end

    # Rewriting every image URL onto a blank host would break every image in
    # every imported post, so the task stops before touching anything.
    it "refuses to run without a media base URL" do
      allow(KantanPress::Config).to receive(:media_base_url).and_return(nil)

      run = run_task("wordpress:import", fixture)

      expect(run.aborted).to include("KANTAN_MEDIA_BASE_URL is not set")
      expect(Post.count).to eq(0)
    end

    it "imports the export and reports the tallies" do
      run = run_task("wordpress:import", fixture)

      expect(run.aborted).to be_nil
      expect(Post.count).to eq(4)
      expect(run.out).to include("Importing #{fixture}", "storage backend: disk", %(media base URL:  "/media"))
      expect(run.out).to match(/posts\s+.*created=4/)
      expect(run.out).to match(/\d+ image\(s\) queued for download/)
      expect(run.out).to include("bin/rails wordpress:media_status")
      expect(run.out).not_to include("bin/jobs")
    end

    it "warns in development that the downloads will not outlive the task" do
      create(:media_item)
      allow(Wordpress::Importer).to receive(:new)
        .and_return(instance_double(Wordpress::Importer, call: { stats: {}, errors: [] }))
      use_async_adapter

      run = run_task("wordpress:import", fixture)

      expect(run.out).to include("1 image(s) queued for download", "stop when this task exits", "/admin/imports/new")
    end

    # The same setting the admin import uses, read the same way: through
    # KantanPress::Config, so a value kept in credentials counts too.
    it "rewrites from the configured legacy host" do
      allow(KantanPress::Config).to receive(:legacy_site_url).and_return("https://techandfi.com")
      allow(Wordpress::Importer).to receive(:new).and_call_original

      run_task("wordpress:import", fixture)

      expect(Wordpress::Importer).to have_received(:new)
        .with(hash_including(path: fixture, legacy_site_url: "https://techandfi.com"))
    end

    it "lists the first twenty errors and says there were more" do
      errors = Array.new(25) { |n| "post p#{n}: RuntimeError boom" }
      importer = instance_double(Wordpress::Importer, call: { stats: { "posts" => { "failed" => 25 } }, errors: errors })
      allow(Wordpress::Importer).to receive(:new).and_return(importer)

      run = run_task("wordpress:import", fixture)

      expect(run.out).to include("25 error(s):", "- post p0: RuntimeError boom", "- post p19: RuntimeError boom", "...")
      expect(run.out).not_to include("post p20:")
    end
  end

  describe "wordpress:retry_media" do
    it "re-enqueues every pending and failed image, and leaves stored ones alone" do
      pending = create(:media_item)
      failed = create(:media_item, :failed)
      create(:media_item, :stored)

      run = run_task("wordpress:retry_media")

      expect(run.out).to include("Re-enqueued 2 image(s).")
      expect(Wordpress::FetchMediaJob).to have_been_enqueued.with(pending.id)
      expect(Wordpress::FetchMediaJob).to have_been_enqueued.with(failed.id)
      expect(Wordpress::FetchMediaJob).to have_been_enqueued.exactly(2).times
      expect(run.out).to include("bin/rails wordpress:media_status")
    end

    it "warns in development that the downloads will not outlive the task" do
      create(:media_item)
      allow(Wordpress::FetchMediaJob).to receive(:perform_later)
      use_async_adapter

      run = run_task("wordpress:retry_media")

      expect(run.out).to include("Re-enqueued 1 image(s).", "stop when this task exits")
    end

    it "gives no next step when there was nothing to queue" do
      run = run_task("wordpress:retry_media")

      expect(run.out).to eq("Re-enqueued 0 image(s).\n")
    end
  end

  describe "wordpress:verify_media" do
    def stored_item(key, present:)
      create(:media_item, :stored, key: key).tap do |item|
        ObjectStore.current.upload(key: key, io: StringIO.new("x")) if present
      end
    end

    it "says all is well when every stored image is in the store" do
      stored_item("wp-content/uploads/2026/05/a.png", present: true)
      stored_item("wp-content/uploads/2026/05/b.png", present: true)

      run = run_task("wordpress:verify_media")

      expect(run.out).to include("Checking 2 stored image(s) against disk", "all 2 present.")
    end

    it "lists what is missing, notes where it was featured, and changes nothing" do
      stored_item("wp-content/uploads/2026/05/a.png", present: true)
      gone = stored_item("wp-content/uploads/2026/05/gone.png", present: false)
      create(:post, slug: "index-funds", featured_media_item: gone)

      run = run_task("wordpress:verify_media")

      expect(run.out).to include("1 of 2 missing from the store:",
                                 "wp-content/uploads/2026/05/gone.png  (featured on index-funds)",
                                 "rake wordpress:verify_media[reset]")
      expect(gone.reload).to be_stored
    end

    it "puts missing images back in the queue when asked to reset" do
      gone = stored_item("wp-content/uploads/2026/05/gone.png", present: false)

      run = run_task("wordpress:verify_media", "reset")

      expect(run.out).to include("Reset to pending", "bin/rails wordpress:retry_media")
      expect(run.out).not_to include("bin/jobs")
      expect(gone.reload).to be_pending
    end

    it "lists the first twenty missing images and says there were more" do
      21.times { |n| stored_item(format("wp-content/uploads/2026/05/gone-%02d.png", n), present: false) }

      run = run_task("wordpress:verify_media")

      expect(run.out).to include("21 of 21 missing", "    ...")
      expect(run.out.scan("wp-content/uploads/2026/05/gone-").size).to eq(20)
    end
  end

  describe "wordpress:rewrite_links" do
    def linking_post(slug)
      create(:post, slug: slug, content: %(<a href="https://techandfi.com/about/">about</a>))
    end

    before { allow(KantanPress::Config).to receive(:legacy_site_url).and_return("https://techandfi.com") }

    # With no old host there is nothing to look for, and "no links found"
    # would be a misleading all-clear.
    it "refuses to run without the old site's address" do
      allow(KantanPress::Config).to receive(:legacy_site_url).and_return(nil)

      run = run_task("wordpress:rewrite_links")

      expect(run.aborted).to include("KANTAN_LEGACY_SITE_URL is not set")
    end

    # A bare "techandfi.com" has no host to compare links against, so every
    # post would look clean.
    it "refuses an address it cannot find a host in" do
      allow(KantanPress::Config).to receive(:legacy_site_url).and_return("techandfi.com")

      run = run_task("wordpress:rewrite_links")

      expect(run.aborted).to include("must be a full address such as https://techandfi.com")
    end

    it "says so when no post links to the old site" do
      create(:post)

      run = run_task("wordpress:rewrite_links")

      expect(run.out).to include("Checking 1 post(s) for links to techandfi.com", "none link to the old site.")
    end

    it "lists the posts it would change, and changes nothing" do
      post = linking_post("index-funds")

      run = run_task("wordpress:rewrite_links")

      expect(run.out).to include("1 of 1 post(s) link to the old site:", "    index-funds",
                                 "rake wordpress:rewrite_links[apply]")
      expect(post.reload.content).to include("https://techandfi.com/about/")
    end

    it "rewrites the links when asked to apply" do
      post = linking_post("index-funds")

      run = run_task("wordpress:rewrite_links", "apply")

      expect(run.out).to include("Rewrote the links in 1 post(s).")
      expect(post.reload.content).to eq(%(<a href="/about/">about</a>))
    end

    it "lists the first twenty posts and says there were more" do
      21.times { |n| linking_post(format("post-%02d", n)) }

      run = run_task("wordpress:rewrite_links")

      expect(run.out).to include("21 of 21 post(s)", "    ...")
      expect(run.out.scan("    post-").size).to eq(20)
    end
  end

  describe "wordpress:media_status" do
    it "counts images by status" do
      create_list(:media_item, 2, :stored)
      create(:media_item)

      run = run_task("wordpress:media_status")

      expect(run.out).to match(/pending\s+1/)
      expect(run.out).to match(/stored\s+2/)
      expect(run.out).not_to include("most recent failures")
    end

    it "shows the most recent failures with their reasons" do
      travel_to(2.days.ago) do
        10.times { |n| create(:media_item, :failed, key: "wp-content/uploads/2026/05/old-#{n}.png") }
      end
      create(:media_item, :failed, key: "wp-content/uploads/2026/05/latest.png", fetch_error: "503 Service Unavailable")

      run = run_task("wordpress:media_status")

      expect(run.out).to include("most recent failures:",
                                 "wp-content/uploads/2026/05/latest.png: 503 Service Unavailable")
    end
  end
end
