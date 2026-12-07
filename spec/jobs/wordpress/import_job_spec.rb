require "rails_helper"

RSpec.describe Wordpress::ImportJob do
  let(:fixture) { Rails.root.join("spec/fixtures/wordpress/techandfi_sample.xml").to_s }
  let(:import) { Import.create!(filename: "techandfi_sample.xml", source_path: fixture) }

  it "runs the importer and records what it did" do
    described_class.perform_now(import.id)

    import.reload
    expect(import).to be_completed
    expect(import.stats.dig("posts", "created")).to eq(4)
    expect(import.started_at).to be_present
    expect(import.finished_at).to be >= import.started_at
  end

  it "leaves the error log empty when nothing went wrong" do
    described_class.perform_now(import.id)

    expect(import.reload.error_log).to be_nil
  end

  it "keeps the importer's per-record errors, one per line" do
    importer = instance_double(Wordpress::Importer,
                               call: { stats: { "posts" => { "failed" => 2 } }, errors: [ "post a: boom", "post b: bang" ] })
    allow(Wordpress::Importer).to receive(:new).and_return(importer)

    described_class.perform_now(import.id)

    expect(import.reload).to be_completed
    expect(import.error_log).to eq("post a: boom\npost b: bang")
  end

  it "passes the configured legacy host and the first user to the importer" do
    author = create(:user)
    allow(KantanPress::Config).to receive(:legacy_site_url).and_return("https://techandfi.com")
    allow(Wordpress::Importer).to receive(:new).and_call_original

    described_class.perform_now(import.id)

    expect(Wordpress::Importer).to have_received(:new)
      .with(path: fixture, legacy_site_url: "https://techandfi.com", author: author)
  end

  # A retried or duplicated job must not import the same file twice over a
  # run that is already going or done.
  it "does nothing for an import that is not pending" do
    import.update!(status: :completed)
    allow(Wordpress::Importer).to receive(:new)

    described_class.perform_now(import.id)

    expect(Wordpress::Importer).not_to have_received(:new)
  end

  describe "when the import blows up" do
    before do
      allow(Wordpress::Importer).to receive(:new).and_raise(Errno::ENOENT, "export.xml")
    end

    it "marks the import failed with the error, then re-raises for the queue" do
      expect { described_class.perform_now(import.id) }.to raise_error(Errno::ENOENT)

      import.reload
      expect(import).to be_failed
      expect(import.error_log).to start_with("Errno::ENOENT: No such file or directory - export.xml")
      expect(import.finished_at).to be_present
    end
  end

  # The upload can be deleted before the job runs; that is not worth retrying.
  it "discards a job whose import no longer exists" do
    expect { described_class.perform_now(-1) }.not_to raise_error
  end
end
