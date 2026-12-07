require "rails_helper"

RSpec.describe Comment do
  let(:post_record) { create(:post) }

  it { is_expected.to validate_presence_of(:content) }
  it { is_expected.to belong_to(:post) }
  it { is_expected.to belong_to(:parent).class_name("Comment").optional }

  it "defaults to approved, which matches comments imported from WordPress" do
    expect(described_class.new).to be_approved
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

    it ".oldest_first orders by when the comment was written, not when it was imported" do
      later = create(:comment, post: post_record, published_at: 1.day.ago)
      earlier = create(:comment, post: post_record, published_at: 1.year.ago)

      expect(described_class.oldest_first).to eq([ earlier, later ])
    end
  end
end
