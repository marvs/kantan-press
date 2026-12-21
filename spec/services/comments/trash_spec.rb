require "rails_helper"

RSpec.describe Comments::Trash do
  let(:post_record) { create(:post) }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)

  it "moves the comment and every reply below it to the Trash, at one time" do
    root = comment
    reply = comment(parent: root)
    nested = comment(parent: reply)
    other = comment

    freeze_time do
      expect(described_class.call(root)).to eq(3)

      expect([ root, reply, nested ].map { |c| c.reload.trashed_at }).to all(eq(Time.current))
    end
    expect(other.reload.trashed_at).to be_nil
  end

  it "uses the time it is given" do
    root = comment
    reply = comment(parent: root)
    at = 1.day.ago.change(usec: 0)

    described_class.call(root, at: at)

    expect([ root, reply ].map { |c| c.reload.trashed_at }).to all(eq(at))
  end

  it "leaves approved as it was, so Restore can put it back" do
    held = comment(approved: false)

    described_class.call(held)

    expect(held.reload).to have_attributes(approved: false, trashed_at: be_present)
  end

  it "does not move a reply that was already in the Trash again" do
    root = comment
    reply = comment(parent: root, trashed_at: 1.day.ago)

    expect(described_class.call(root)).to eq(1)
    expect(reply.reload.trashed_at).to be_within(1.second).of(1.day.ago)
  end
end
