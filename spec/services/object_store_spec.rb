require "rails_helper"

RSpec.describe ObjectStore do
  # The global before hook swaps in a FakeObjectStore; these examples are about
  # what ObjectStore builds when nothing has been swapped in.
  before { described_class.reset! }

  describe ".build" do
    it "builds a disk backend when the disk backend is configured" do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:disk)

      expect(described_class.build).to be_a(ObjectStore::DiskBackend)
    end

    it "builds an S3 backend from the S3 configuration" do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:s3)
      allow(KantanPress::Config).to receive(:s3_config!).and_return(
        endpoint: "https://s3.example.test", bucket: "media", region: "auto",
        access_key_id: "AKIDEXAMPLE", secret_access_key: "secret"
      )

      backend = described_class.build

      expect(backend).to be_a(ObjectStore::S3Backend)
      expect(backend.bucket).to eq("media")
    end

    # s3_config! is the check that names the missing variables; building must
    # go through it rather than handing the client a half-empty config.
    it "refuses to build an S3 backend that is not configured" do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:s3)
      allow(KantanPress::Config).to receive(:s3_config!).and_call_original
      allow(KantanPress::Config).to receive(:s3_config).and_return(
        endpoint: nil, bucket: nil, region: "auto", access_key_id: nil, secret_access_key: nil
      )

      expect { described_class.build }.to raise_error(KantanPress::Config::Error, /KANTAN_S3_BUCKET/)
    end

    it "rejects a backend name it does not know" do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:ftp)

      expect { described_class.build }.to raise_error(KantanPress::Config::Error, /:ftp/)
    end
  end

  describe ".current" do
    it "builds once and reuses the backend" do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:disk)

      expect(described_class.current).to be(described_class.current)
    end

    it "builds afresh after reset!" do
      allow(KantanPress::Config).to receive(:storage_backend).and_return(:disk)
      first = described_class.current

      described_class.reset!

      expect(described_class.current).not_to be(first)
    end

    it "returns a backend that was assigned explicitly" do
      fake = FakeObjectStore.new
      described_class.current = fake

      expect(described_class.current).to be(fake)
    end
  end
end
