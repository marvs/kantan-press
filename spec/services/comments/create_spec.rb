require "rails_helper"

RSpec.describe Comments::Create do
  let(:post_record) { create(:post) }
  let(:params) { { "author_name" => "Ana", "content" => "Great write-up." } }

  before do
    allow(Comments::TurnstileVerifier).to receive(:call).and_return(true)
  end

  def create_comment(params: self.params, token: "reader-token")
    described_class.call(post: post_record, params: params, turnstile_token: token)
  end

  it "saves the comment with the name and the text the reader typed" do
    comment = create_comment

    expect(comment).to be_persisted
    expect(comment).to have_attributes(post: post_record, author_name: "Ana", content: "Great write-up.")
  end

  it "stamps the time it was written" do
    freeze_time do
      expect(create_comment.published_at).to eq(Time.current)
    end
  end

  it "trims spaces from both fields" do
    comment = create_comment(params: { "author_name" => "  Ana ", "content" => "\n Hello \n" })

    expect(comment).to have_attributes(author_name: "Ana", content: "Hello")
  end

  # A browser counts a line break as one character for maxlength, then sends
  # it as \r\n. Without this a comment at the limit passes in the browser and
  # fails here.
  it "stores line breaks as \\n, and counts each as one character" do
    text = "#{"a" * (Comment::MAX_CONTENT_LENGTH - 11)}#{"\r\n" * 10}b"

    comment = create_comment(params: params.merge("content" => text))

    expect(comment).to be_persisted
    expect(comment.content).not_to include("\r")
    expect(comment.content.length).to eq(Comment::MAX_CONTENT_LENGTH)
  end

  it "holds the comment by default" do
    expect(create_comment).not_to be_approved
  end

  it "shows the comment at once when the admin turned that on" do
    SiteSetting.set(:publish_new_comments, "1")

    expect(create_comment).to be_approved
  end

  it "passes the token to Turnstile" do
    create_comment(token: "the-widget-token")

    expect(Comments::TurnstileVerifier).to have_received(:call).with("the-widget-token")
  end

  describe "when Turnstile refuses the token" do
    before { allow(Comments::TurnstileVerifier).to receive(:call).and_return(false) }

    it "saves nothing and says why" do
      comment = nil

      expect { comment = create_comment }.not_to change(Comment, :count)
      expect(comment).not_to be_persisted
      expect(comment.errors[:base].join).to match(/robot/i)
    end

    it "keeps what the reader typed, for the form to show again" do
      comment = create_comment

      expect(comment).to have_attributes(author_name: "Ana", content: "Great write-up.")
    end
  end

  describe "invalid input" do
    it "refuses a blank name" do
      comment = create_comment(params: params.merge("author_name" => "  "))

      expect(comment).not_to be_persisted
      expect(comment.errors.full_messages).to include("Name can't be blank")
    end

    it "refuses a blank comment" do
      comment = create_comment(params: params.merge("content" => ""))

      expect(comment.errors.full_messages).to include("Comment can't be blank")
    end

    it "refuses a comment over the limit" do
      comment = create_comment(params: params.merge("content" => "a" * (Comment::MAX_CONTENT_LENGTH + 1)))

      expect(comment).not_to be_persisted
    end

    # A Turnstile token is good once. Checking it for input that fails anyway
    # spends a call to Cloudflare and gains nothing.
    it "does not ask Turnstile" do
      create_comment(params: params.merge("author_name" => ""))

      expect(Comments::TurnstileVerifier).not_to have_received(:call)
    end

    # permit lets an uploaded file through as a scalar, and a hand-made POST
    # can send any shape.
    it "treats a field that is not a string as blank" do
      upload = Rack::Test::UploadedFile.new(StringIO.new("x"), "text/plain", original_filename: "x.txt")
      comment = create_comment(params: { "author_name" => upload, "content" => [ "a" ] })

      expect(comment).not_to be_persisted
      expect(comment.errors.full_messages).to include("Name can't be blank", "Comment can't be blank")
    end
  end

  describe "a reply" do
    let(:parent) { create(:comment, post: post_record, approved: true) }

    it "answers a shown comment on the same post" do
      comment = create_comment(params: params.merge("parent_id" => parent.id.to_s))

      expect(comment.parent).to eq(parent)
    end

    # The reader cannot see a held comment, so the form cannot have offered it.
    it "becomes a top-level comment when the parent is held" do
      parent.update!(approved: false)

      comment = create_comment(params: params.merge("parent_id" => parent.id.to_s))

      expect(comment).to be_persisted
      expect(comment.parent).to be_nil
    end

    it "becomes a top-level comment when the parent is on another post" do
      elsewhere = create(:comment, approved: true)

      comment = create_comment(params: params.merge("parent_id" => elsewhere.id.to_s))

      expect(comment.parent).to be_nil
    end

    it "becomes a top-level comment when the parent does not exist" do
      comment = create_comment(params: params.merge("parent_id" => "999999"))

      expect(comment.parent).to be_nil
    end

    it "ignores a parent_id that is not a number" do
      comment = create_comment(params: params.merge("parent_id" => { "id" => "1" }))

      expect(comment).to be_persisted
      expect(comment.parent).to be_nil
    end
  end

  # Two fields only. Anything else the POST carries is dropped.
  it "ignores fields the form does not have" do
    comment = create_comment(params: params.merge("approved" => "1", "author_url" => "https://spam.example",
                                                  "author_email" => "x@example.com", "post_id" => "0"))

    expect(comment).to have_attributes(approved: false, author_url: nil, author_email: nil, post: post_record)
  end
end
