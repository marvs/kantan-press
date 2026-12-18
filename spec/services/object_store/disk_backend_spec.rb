require "rails_helper"

RSpec.describe ObjectStore::DiskBackend do
  # A throwaway root, never public/media: a spec that wrote there would mix
  # its files in with images a developer had actually imported. The root sits
  # one level inside a sandbox so that a traversal which did escape lands
  # somewhere this spec owns and removes, not in the shared tmp directory.
  let(:sandbox) { Pathname.new(Dir.mktmpdir("kantan-disk-store")) }
  let(:root) { sandbox.join("media") }
  let(:backend) { described_class.new(root: root) }
  let(:key) { "wp-content/uploads/2026/05/photo.png" }

  after { FileUtils.remove_entry(sandbox, true) }

  def upload(key, body = "bytes") = backend.upload(key: key, io: StringIO.new(body), content_type: "image/png")

  it "defaults to public/media, which Rails serves without a controller" do
    expect(described_class.new.root).to eq(Rails.root.join("public", "media"))
  end

  describe "#upload" do
    it "writes the bytes under the root, creating the directories, and returns the key" do
      expect(upload(key, "\x89PNG")).to eq(key)

      expect(root.join(key).binread).to eq("\x89PNG".b)
    end

    it "replaces an object that is already there" do
      upload(key, "first")
      upload(key, "second")

      expect(root.join(key).read).to eq("second")
    end

    it "treats a leading slash as part of the key, not as the filesystem root" do
      upload("/#{key}")

      expect(root.join(key)).to exist
    end
  end

  describe "#exist?" do
    it "is true for an uploaded object" do
      upload(key)

      expect(backend.exist?(key)).to be(true)
    end

    it "is false for a key that was never uploaded" do
      expect(backend.exist?(key)).to be(false)
    end

    it "is false for a directory, which is not an object" do
      upload(key)

      expect(backend.exist?("wp-content/uploads")).to be(false)
    end
  end

  describe "#delete" do
    it "removes the object" do
      upload(key)

      backend.delete(key)

      expect(backend.exist?(key)).to be(false)
    end

    # Deleting a media item whose file is already gone must not fail, or the
    # row can never be removed from the admin.
    it "does nothing for a key that is not there" do
      expect { backend.delete(key) }.not_to raise_error
    end
  end

  describe "#path_for" do
    it "refuses a key that climbs out of the root" do
      expect { backend.path_for("../../config/master.key") }.to raise_error(ArgumentError, /unsafe object key/)
    end

    it "refuses a traversal hidden in the middle of the key" do
      expect { backend.upload(key: "wp-content/../../evil.rb", io: StringIO.new("x")) }
        .to raise_error(ArgumentError)

      expect(sandbox.join("evil.rb")).not_to exist
    end
  end

  describe "#url_for" do
    it "joins the key onto the media base URL" do
      allow(KantanPress::Config).to receive(:media_base_url).and_return("/media")

      expect(backend.url_for(key)).to eq("/media/#{key}")
    end
  end
end
