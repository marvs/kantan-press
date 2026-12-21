require "rails_helper"

RSpec.describe Comments::Restore do
  let(:post_record) { create(:post) }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)

  it "takes the comment and its replies out of the Trash, approved or held as they were" do
    root = comment(approved: true)
    reply = comment(parent: root, approved: false)
    Comments::Trash.call(root)

    expect(described_class.call(root)).to eq(2)

    expect(root.reload).to have_attributes(trashed_at: nil, approved: true)
    expect(reply.reload).to have_attributes(trashed_at: nil, approved: false)
  end

  # The admin trashed the spam reply on its own, then the thread. Restore brings
  # back what went into the Trash with the comment, and no more.
  it "leaves a reply that went into the Trash before its thread, with its own replies" do
    root = comment
    spam = comment(parent: root, trashed_at: 1.day.ago)
    spam_reply = comment(parent: spam, trashed_at: spam.trashed_at)
    other_reply = comment(parent: root)
    Comments::Trash.call(root)

    expect(described_class.call(root)).to eq(2)

    expect([ root, other_reply ].map { |c| c.reload.trashed_at }).to all(be_nil)
    expect([ spam, spam_reply ].map { |c| c.reload.trashed_at }).to all(be_present)
  end

  # A reply below one that stays in the Trash would show on the site out of its
  # thread, even with the same time as the comment.
  it "brings back a reply only together with the comment it answers" do
    root = comment
    stays = comment(parent: root, trashed_at: 1.day.ago)
    Comments::Trash.call(root)
    below = comment(parent: stays, trashed_at: root.reload.trashed_at)

    expect(described_class.call(root)).to eq(1)
    expect(below.reload.trashed_at).to be_present
  end

  # A reply on the site with its parent in the Trash would show as a top-level
  # comment, out of its thread.
  it "refuses a reply whose parent is still in the Trash" do
    root = comment
    reply = comment(parent: root)
    Comments::Trash.call(root)

    expect(described_class.call(reply)).to be_nil
    expect(reply.reload.trashed_at).to be_present
  end

  it "refuses a comment that is not in the Trash" do
    kept = comment
    trashed_reply = comment(parent: kept, trashed_at: 1.minute.ago)

    expect(described_class.call(kept)).to be_nil
    expect(trashed_reply.reload.trashed_at).to be_present
  end

  it "restores a parent loop, whose parent is inside its own thread" do
    a = comment
    b = comment(parent: a)
    a.update_columns(parent_id: b.id)
    Comments::Trash.call(a)

    expect(described_class.call(a)).to eq(2)
  end

  # A re-import can thread two comments into a loop after each went into the
  # Trash on its own. Refusing both would leave them there for good.
  it "restores each side of a parent loop whose comments went into the Trash apart" do
    a = comment(trashed_at: 2.days.ago)
    b = comment(parent: a, trashed_at: 1.day.ago)
    a.update_columns(parent_id: b.id)

    expect(described_class.call(a)).to eq(1)
    expect(described_class.call(b)).to eq(1)
  end
end
