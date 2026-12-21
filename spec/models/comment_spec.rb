require "rails_helper"

RSpec.describe Comment do
  let(:post_record) { create(:post) }

  it { is_expected.to validate_presence_of(:content) }
  it { is_expected.to belong_to(:post) }
  it { is_expected.to belong_to(:parent).class_name("Comment").optional }

  it "defaults to approved, which matches comments imported from WordPress" do
    expect(described_class.new).to be_approved
  end

  # The rules for a comment a reader sends from the form. They run only in the
  # :reader context, so an imported comment keeps saving as WordPress had it.
  describe "a reader's comment" do
    def reader_comment(**attributes)
      described_class.new(post: post_record, author_name: "Ana", content: "Nice post.", **attributes)
    end

    it "is valid with a name and a comment" do
      expect(reader_comment.valid?(:reader)).to be(true)
    end

    it "needs a name" do
      comment = reader_comment(author_name: "")

      expect(comment.valid?(:reader)).to be(false)
      expect(comment.errors.full_messages).to include("Name can't be blank")
    end

    it "caps the name at #{Comment::MAX_AUTHOR_NAME_LENGTH} characters" do
      expect(reader_comment(author_name: "a" * Comment::MAX_AUTHOR_NAME_LENGTH).valid?(:reader)).to be(true)

      comment = reader_comment(author_name: "a" * (Comment::MAX_AUTHOR_NAME_LENGTH + 1))
      expect(comment.valid?(:reader)).to be(false)
      expect(comment.errors.full_messages.join).to include("Name is too long")
    end

    it "needs a comment" do
      comment = reader_comment(content: "")

      expect(comment.valid?(:reader)).to be(false)
      expect(comment.errors.full_messages).to include("Comment can't be blank")
    end

    it "caps the comment at #{Comment::MAX_CONTENT_LENGTH} characters" do
      expect(reader_comment(content: "a" * Comment::MAX_CONTENT_LENGTH).valid?(:reader)).to be(true)

      comment = reader_comment(content: "a" * (Comment::MAX_CONTENT_LENGTH + 1))
      expect(comment.valid?(:reader)).to be(false)
      expect(comment.errors.full_messages.join).to include("Comment is too long")
    end

    it "does not apply to an imported comment, which may have no name" do
      expect(reader_comment(author_name: "").valid?).to be(true)
      expect(reader_comment(content: "a" * (Comment::MAX_CONTENT_LENGTH + 1)).valid?).to be(true)
    end
  end

  describe "replies" do
    it "belong to their parent" do
      parent = create(:comment, post: post_record)
      reply = create(:comment, post: post_record, parent: parent)

      expect(parent.replies).to eq([ reply ])
    end

    # parent_id is a real foreign key, so a parent cannot be deleted while a
    # reply still points at it.
    it "are destroyed with their parent, all the way down" do
      parent = create(:comment, post: post_record)
      reply = create(:comment, post: post_record, parent: parent)
      nested = create(:comment, post: post_record, parent: reply)

      parent.destroy

      expect(described_class.where(id: [ parent.id, reply.id, nested.id ])).to be_empty
    end
  end

  it "is destroyed with its post" do
    comment = create(:comment, post: post_record)

    post_record.destroy

    expect(described_class.exists?(comment.id)).to be(false)
  end

  describe "scopes" do
    it ".approved leaves out held comments" do
      shown = create(:comment, post: post_record, approved: true)
      create(:comment, post: post_record, approved: false)

      expect(described_class.approved).to eq([ shown ])
    end

    # Every public query goes through .approved, so this is what keeps a
    # trashed comment off the site.
    it ".approved leaves out trashed comments, approved or not" do
      shown = create(:comment, post: post_record, approved: true)
      create(:comment, post: post_record, approved: true, trashed_at: 1.minute.ago)

      expect(described_class.approved).to eq([ shown ])
    end

    it ".held is the comments waiting for approval, not the trashed ones" do
      waiting = create(:comment, post: post_record, approved: false)
      create(:comment, post: post_record, approved: false, trashed_at: 1.minute.ago)
      create(:comment, post: post_record, approved: true)

      expect(described_class.held).to eq([ waiting ])
    end

    it ".kept and .trashed split the comments by the Trash" do
      kept = create(:comment, post: post_record)
      trashed = create(:comment, post: post_record, trashed_at: 1.minute.ago)

      expect(described_class.kept).to eq([ kept ])
      expect(described_class.trashed).to eq([ trashed ])
    end

    it "Post#approved_comments leaves out trashed comments" do
      shown = create(:comment, post: post_record)
      create(:comment, post: post_record, trashed_at: 1.minute.ago)

      expect(post_record.approved_comments).to eq([ shown ])
    end

    it ".oldest_first orders by when the comment was written, not when it was imported" do
      later = create(:comment, post: post_record, published_at: 1.day.ago)
      earlier = create(:comment, post: post_record, published_at: 1.year.ago)

      expect(described_class.oldest_first).to eq([ earlier, later ])
    end
  end
end
