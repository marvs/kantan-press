require "rails_helper"

RSpec.describe ObjectStore::S3Backend do
  # The SDK's HTTP calls are stubbed with WebMock rather than the client being
  # mocked, so these examples pin the requests that actually go over the wire —
  # in particular the path-style URL that R2 and Spaces need.
  let(:endpoint) { "https://s3.example.test" }
  let(:key) { "wp-content/uploads/2026/05/photo.png" }
  let(:object_url) { "#{endpoint}/media-bucket/#{key}" }

  let(:backend) do
    described_class.new(endpoint: endpoint, bucket: "media-bucket", region: "auto",
                        access_key_id: "AKIDEXAMPLE", secret_access_key: "not-a-real-secret")
  end

  def s3_error(code, status)
    { status: status, headers: { "Content-Type" => "application/xml" },
      body: %(<?xml version="1.0" encoding="UTF-8"?><Error><Code>#{code}</Code><Message>#{code}</Message></Error>) }
  end

  describe "#upload" do
    it "PUTs the bytes to a path-style URL with the content type, and returns the key" do
      stub = stub_request(:put, object_url)
               .with(body: "\x89PNG-bytes", headers: { "Content-Type" => "image/png" })
               .to_return(status: 200)

      result = backend.upload(key: key, io: StringIO.new("\x89PNG-bytes"), content_type: "image/png")

      expect(result).to eq(key)
      expect(stub).to have_been_requested
    end

    # Without a type the bucket would serve the object with whatever it
    # guesses, which for some providers is nothing a browser will render.
    it "falls back to application/octet-stream when no content type is given" do
      stub = stub_request(:put, object_url)
               .with(headers: { "Content-Type" => "application/octet-stream" })
               .to_return(status: 200)

      backend.upload(key: key, io: StringIO.new("bytes"), content_type: "")

      expect(stub).to have_been_requested
    end

    # The key is the real filename, accents and all. The browser asks the CDN
    # for the same bytes percent-encoded, so that is the path the object needs.
    it "stores a key with non-ASCII characters under its percent-encoded path" do
      stub = stub_request(:put, "#{endpoint}/media-bucket/wp-content/uploads/2020/12/vai%C4%8Diul%C4%97nas.jpg")
               .to_return(status: 200)

      backend.upload(key: "wp-content/uploads/2020/12/vaičiulėnas.jpg", io: StringIO.new("bytes"), content_type: "image/jpeg")

      expect(stub).to have_been_requested
    end

    it "signs the request for the configured region" do
      stub_request(:put, object_url).to_return(status: 200)

      backend.upload(key: key, io: StringIO.new("bytes"), content_type: "image/png")

      expect(a_request(:put, object_url).with { |request|
        request.headers["Authorization"].include?("/auto/s3/aws4_request")
      }).to have_been_made
    end

    it "turns a refusal from the bucket into an UploadError naming the key" do
      stub_request(:put, object_url).to_return(s3_error("AccessDenied", 403))

      expect {
        backend.upload(key: key, io: StringIO.new("bytes"), content_type: "image/png")
      }.to raise_error(ObjectStore::UploadError, /failed to upload #{Regexp.escape(key)}/)
    end
  end

  describe "#exist?" do
    it "is true when HEAD finds the object" do
      stub_request(:head, object_url).to_return(status: 200)

      expect(backend.exist?(key)).to be(true)
    end

    it "is false when HEAD gets a 404" do
      stub_request(:head, object_url).to_return(status: 404)

      expect(backend.exist?(key)).to be(false)
    end

    # wordpress:verify_media[reset] re-queues every object reported missing.
    # Bad credentials must surface as an error, not as "every image is gone".
    it "raises rather than reporting a permissions failure as a missing object" do
      stub_request(:head, object_url).to_return(status: 403)

      expect { backend.exist?(key) }.to raise_error(Aws::S3::Errors::ServiceError)
    end
  end

  describe "#delete" do
    it "DELETEs the object" do
      stub = stub_request(:delete, object_url).to_return(status: 204)

      backend.delete(key)

      expect(stub).to have_been_requested
    end
  end

  describe "#url_for" do
    # The public URL is the CDN host, never the API endpoint, which is not
    # publicly readable.
    it "joins the key onto the media base URL rather than the endpoint" do
      allow(KantanPress::Config).to receive(:media_base_url).and_return("https://cdn.example.test")

      expect(backend.url_for(key)).to eq("https://cdn.example.test/#{key}")
    end
  end
end
