require "rails_helper"

RSpec.describe "kantan:storage_check" do
  # ObjectStore.current is the in-memory FakeObjectStore here, so the
  # round-trip exercises the task's own logic without a bucket.
  def store = ObjectStore.current

  it "round-trips an object through the store and cleans up after itself" do
    run = run_task("kantan:storage_check")

    expect(run.aborted).to be_nil
    expect(run.out).to match(/backend\s+disk/)
    expect(run.out).to include("uploading kantan-press-storage-check/", "confirming it exists ... ok",
                               "deleting ... ok", "Storage is ready.")
    expect(store.keys).to be_empty
  end

  it "shows what a public image URL will look like" do
    allow(KantanPress::Config).to receive(:media_base_url).and_return("https://cdn.example.test")

    run = run_task("kantan:storage_check")

    expect(run.out).to include("https://cdn.example.test/wp-content/uploads/2026/05/example.png")
  end

  it "does not claim storage is ready when the object cannot be found again" do
    allow(store).to receive(:exist?).and_return(false)

    run = run_task("kantan:storage_check")

    expect(run.out).to include("confirming it exists ... FAILED")
    expect(run.out).not_to include("Storage is ready.")
  end

  it "refuses to go on without a media base URL" do
    allow(KantanPress::Config).to receive(:media_base_url).and_return(nil)

    run = run_task("kantan:storage_check")

    expect(run.out).to match(/media base URL\s+\(not set\)/)
    expect(run.aborted).to include("KANTAN_MEDIA_BASE_URL is not set")
    expect(run.out).not_to include("Round-trip")
  end

  it "reports a failed upload instead of a stack trace" do
    allow(store).to receive(:upload).and_raise(ObjectStore::UploadError, "failed to upload x: AccessDenied")

    run = run_task("kantan:storage_check")

    expect(run.aborted).to include("ObjectStore::UploadError: failed to upload x: AccessDenied")
  end

  it "reports a configuration error on its own" do
    allow(ObjectStore).to receive(:current)
      .and_raise(KantanPress::Config::Error, "S3 storage is selected but not configured.")

    run = run_task("kantan:storage_check")

    expect(run.aborted).to include("S3 storage is selected but not configured.")
    expect(run.aborted).not_to include("KantanPress::Config::Error")
  end

  describe "on S3" do
    let(:secret) { "wJalrXUtnFEMI-K7MDENG-bPxRfiCYEXAMPLEKEY" }

    before do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:s3)
      allow(KantanPress::Config).to receive(:media_base_url).and_return("https://cdn.example.test")
      allow(KantanPress::Config).to receive(:s3_config).and_return(
        endpoint: "https://sgp1.digitaloceanspaces.com", bucket: "techandfi-media", region: "sgp1",
        access_key_id: "DO00EXAMPLEKEYID", secret_access_key: secret
      )
    end

    it "shows where it will write" do
      run = run_task("kantan:storage_check")

      expect(run.out).to match(/endpoint\s+https:\/\/sgp1\.digitaloceanspaces\.com/)
      expect(run.out).to match(/bucket\s+techandfi-media/)
      expect(run.out).to match(/region\s+sgp1/)
    end

    # The output of this task gets pasted into chats and tickets.
    it "masks the credentials rather than printing them" do
      run = run_task("kantan:storage_check")

      expect(run.out).not_to include(secret)
      expect(run.out).not_to include("DO00EXAMPLEKEYID")
      expect(run.out).to include("wJal…EKEY (#{secret.length} chars)")
    end

    it "warns when the media URL is the R2 API endpoint, which is not publicly readable" do
      allow(KantanPress::Config).to receive(:media_base_url)
        .and_return("https://abc123.r2.cloudflarestorage.com/techandfi-media")

      run = run_task("kantan:storage_check")

      expect(run.err).to include("points at the S3 API endpoint")
    end
  end
end
