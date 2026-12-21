require "rails_helper"

RSpec.describe Comments::Subtree do
  let(:post_record) { create(:post) }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)

  it "is the comment alone when it has no replies" do
    lone = comment

    expect(described_class.call(lone)).to eq([ lone.id ])
  end

  it "is the comment first, then every reply below it, held and trashed ones too" do
    root = comment
    reply = comment(parent: root, approved: false)
    nested = comment(parent: reply, trashed_at: 1.minute.ago)
    comment # another thread

    expect(described_class.call(root)).to eq([ root.id, reply.id, nested.id ])
  end

  # Imported rows are not checked against each other.
  it "stops at a parent loop" do
    a = comment
    b = comment(parent: a)
    a.update_columns(parent_id: b.id)

    expect(described_class.call(a)).to contain_exactly(a.id, b.id)
  end
end
