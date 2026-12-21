require "rails_helper"

RSpec.describe Comments::DeleteForever do
  let(:post_record) { create(:post) }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)

  it "deletes a trashed comment and every reply below it" do
    root = comment
    reply = comment(parent: root)
    nested = comment(parent: reply)
    other = comment
    Comments::Trash.call(root)

    expect(described_class.call(root)).to eq(3)

    expect(Comment.where(id: [ root.id, reply.id, nested.id ])).to be_empty
    expect(Comment.exists?(other.id)).to be(true)
  end

  it "refuses a comment that is not in the Trash, and deletes nothing" do
    kept = comment

    expect(described_class.call(kept)).to be_nil
    expect(Comment.exists?(kept.id)).to be(true)
  end

  # dependent: :destroy would walk the loop forever.
  it "deletes a parent loop" do
    a = comment
    b = comment(parent: a)
    a.update_columns(parent_id: b.id)
    Comments::Trash.call(a)

    expect(described_class.call(a)).to eq(2)
    expect(Comment.where(id: [ a.id, b.id ])).to be_empty
  end
end
