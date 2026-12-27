require "rails_helper"

RSpec.describe MediaUploader do
  let(:store) { FakeObjectStore.new }
  let(:clock) { class_double(Time, current: Time.utc(2026, 5, 9, 12)) }
  let(:uploader) { described_class.new(store: store, clock: clock) }

  def call(filename = "photo.png", bytes = png_bytes, type: "image/png")
    uploader.call(uploaded(filename, bytes, type: type))
  end

  describe "a successful upload" do
    it "puts the bytes in the store with the declared type" do
      item = call

      expect(store.uploads[item.key]).to eq(body: png_bytes, content_type: "image/png")
    end

    it "records a stored media item with its size, type and title" do
      item = call("Sunset over Manila.png")

      expect(item).to be_persisted
      expect(item).to have_attributes(
        status: "stored", content_type: "image/png", byte_size: png_bytes.bytesize,
        title: "Sunset over Manila", filename: "sunset-over-manila.png",
        uploaded_at: Time.utc(2026, 5, 9, 12)
      )
    end

    it "files the key under the WordPress year/month layout" do
      expect(call.key).to eq("wp-content/uploads/2026/05/photo.png")
    end

    it "adds a suffix rather than overwriting a key already taken" do
      first = call
      second = call

      expect(second.key).to match(%r{\Awp-content/uploads/2026/05/photo-\h{8}\.png\z})
      expect(store.uploads.keys).to contain_exactly(first.key, second.key)
    end

    it "falls back to a generic name when the filename has nothing usable in it" do
      expect(call("★★★.png").key).to eq("wp-content/uploads/2026/05/upload.png")
    end

    it "drops any directory the browser sent with the filename" do
      expect(call("../../etc/photo.png").key).to eq("wp-content/uploads/2026/05/photo.png")
    end

    it "ignores parameters on the declared type" do
      expect(call(type: "image/png; charset=binary").content_type).to eq("image/png")
    end

    # Some browsers send application/octet-stream for formats they do not
    # recognise, AVIF in particular; the extension is the only hint left.
    it "uses the extension when the browser declares a generic type" do
      expect(call("photo.webp", webp_bytes, type: "application/octet-stream").content_type).to eq("image/webp")
    end

    it "takes every type it says it takes" do
      { "a.jpg" => jpeg_bytes, "b.jpeg" => jpeg_bytes, "c.png" => png_bytes, "d.gif" => gif_bytes,
        "e.webp" => webp_bytes, "f.avif" => avif_bytes, "g.svg" => svg_bytes }.each do |filename, bytes|
        type = Rack::Mime.mime_type(File.extname(filename), "image/avif")

        expect(call(filename, bytes, type: type)).to have_attributes(content_type: type, filename: filename)
      end
    end

    # The web server on a developer's machine goes by the end of the name. A PNG
    # with a script in its metadata, called photo.html, would be a page there.
    it "ends the stored name as the picture does, whatever the uploader called it" do
      expect(call("photo.html").key).to eq("wp-content/uploads/2026/05/photo.png")
      expect(call("blob").key).to eq("wp-content/uploads/2026/05/blob.png")
      expect(call("Photo.JPEG", jpeg_bytes, type: "image/jpeg").key).to eq("wp-content/uploads/2026/05/photo.jpeg")
    end
  end

  describe "what it refuses" do
    it "refuses nothing at all" do
      expect { uploader.call(nil) }.to raise_error(described_class::Error, "No file was received.")
    end

    # params[:file] is whatever the request sent; a hand-made POST can make it
    # a string, which must be a validation error and not a 500.
    it "refuses a value that is not an uploaded file" do
      expect { uploader.call("photo.png") }.to raise_error(described_class::Error, "No file was received.")
    end

    it "refuses a type that is not an image" do
      expect { call("notes.pdf", "%PDF-1.7", type: "application/pdf") }
        .to raise_error(described_class::Error, "application/pdf is not an allowed image type. " \
                                                "Use JPEG, PNG, GIF, WebP, AVIF or SVG.")
    end

    # The name and the type come from the uploader. Served back as image/png, a
    # page called photo.png is a page of this site that runs its script.
    it "refuses a file that is not the image it says it is" do
      [ "<!doctype html><script>alert(1)</script>", "%PDF-1.7", "\x89PNG but not really" ].each do |bytes|
        expect { call("photo.png", bytes) }
          .to raise_error(described_class::Error, "The file is not a PNG image, whatever its name says. " \
                                                  "Save it as a JPEG, PNG or WebP image first.")
      end
    end

    it "refuses a page that says it is an SVG" do
      expect { call("logo.svg", "<html><script>alert(1)</script></html>", type: "image/svg+xml") }
        .to raise_error(described_class::Error, /\AThe file is not an SVG image/)
    end

    it "gives the right name of a picture that has the wrong one" do
      expect { call("My photo.jpg", webp_bytes, type: "image/jpeg") }
        .to raise_error(described_class::Error, "The file is a WebP image, not a JPEG. " \
                                                "Rename it to My photo.webp, then upload it again.")
      expect { call("photo.png", jpeg_bytes) }.to raise_error(described_class::Error, /Rename it to photo\.jpg,/)
    end

    it "refuses a generic type whose extension is not an image either" do
      expect { call("payload.html", "<script>", type: "application/octet-stream") }
        .to raise_error(described_class::Error, /text\/html is not an allowed image type/)
    end

    it "refuses an empty file" do
      expect { call("photo.png", "") }.to raise_error(described_class::Error, "File is empty.")
    end

    it "refuses a file over the size cap" do
      stub_const("MediaUploader::MAX_BYTES", 16)

      expect { call("photo.png", "x" * 17) }.to raise_error(described_class::Error, /larger than/)
    end

    # A cap applied once the whole file is already a Ruby string caps nothing
    # that matters, so the size is checked from the upload first.
    it "rejects an oversized file without reading it" do
      stub_const("MediaUploader::MAX_BYTES", 16)
      file = uploaded("photo.png", "x" * 17, type: "image/png")
      allow(file).to receive(:read).and_call_original

      expect { uploader.call(file) }.to raise_error(described_class::Error, /larger than/)
      expect(file).not_to have_received(:read)
    end

    it "stores nothing and records nothing when it refuses" do
      expect { call("notes.pdf", "%PDF", type: "application/pdf") }.to raise_error(described_class::Error)

      expect(store.uploads).to be_empty
      expect(MediaItem.count).to eq(0)
    end
  end

  # For a caller that shows an image without keeping it, such as the post
  # preview. The refusals are the ones above: call goes through read.
  describe ".read" do
    it "returns the type and the bytes of an image it would accept, and stores nothing" do
      expect(described_class.read(uploaded("photo.png", png_bytes))).to eq([ "image/png", png_bytes ])
      expect(ObjectStore.current.uploads).to be_empty
      expect(MediaItem.count).to eq(0)
    end

    it "refuses what call refuses" do
      expect { described_class.read("photo.png") }.to raise_error(described_class::Error, "No file was received.")
      expect { described_class.read(uploaded("notes.pdf", "%PDF")) }
        .to raise_error(described_class::Error, /\Aapplication\/pdf is not an allowed image type/)
      expect { described_class.read(uploaded("photo.png", "<html>")) }
        .to raise_error(described_class::Error, /\AThe file is not a PNG image/)
    end
  end

  it "records nothing when the store fails, so no row points at a missing object" do
    allow(store).to receive(:upload).and_raise(ObjectStore::UploadError, "bucket said no")

    expect { call }.to raise_error(ObjectStore::UploadError)
    expect(MediaItem.count).to eq(0)
  end
end
