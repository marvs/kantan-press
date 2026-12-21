require "rails_helper"

RSpec.describe Comments::ThreadOrder do
  let(:post_record) { create(:post) }

  def comment(name, at:, parent: nil)
    create(:comment, post: post_record, author_name: name, parent: parent, published_at: at)
  end

  def thread(comments) = described_class.call(comments).map { |entry| [ entry.comment.author_name, entry.reply ] }

  it "lists top-level comments oldest first" do
    later = comment("Later", at: 1.hour.ago)
    earlier = comment("Earlier", at: 2.hours.ago)

    expect(thread([ later, earlier ])).to eq([ [ "Earlier", false ], [ "Later", false ] ])
  end

  # Before threading, a reply sat in date order and could land under whichever
  # comment came just before it.
  it "puts each reply straight after the comment it answers" do
    first = comment("First", at: 3.hours.ago)
    second = comment("Second", at: 2.hours.ago)
    reply = comment("Reply to first", at: 1.hour.ago, parent: first)

    expect(thread([ first, second, reply ])).to eq(
      [ [ "First", false ], [ "Reply to first", true ], [ "Second", false ] ]
    )
  end

  it "follows a reply to a reply, depth first, oldest first at each level" do
    root = comment("Root", at: 5.hours.ago)
    late_reply = comment("Late reply", at: 2.hours.ago, parent: root)
    early_reply = comment("Early reply", at: 4.hours.ago, parent: root)
    nested = comment("Reply to early", at: 1.hour.ago, parent: early_reply)

    expect(thread([ nested, late_reply, root, early_reply ])).to eq(
      [ [ "Root", false ], [ "Early reply", true ], [ "Reply to early", true ], [ "Late reply", true ] ]
    )
  end

  # The parent was held or deleted after the reply was approved.
  it "shows a reply whose parent is not shown as a top-level comment" do
    hidden = comment("Hidden", at: 3.hours.ago)
    orphan = comment("Orphan", at: 2.hours.ago, parent: hidden)
    other = comment("Other", at: 1.hour.ago)

    expect(thread([ orphan, other ])).to eq([ [ "Orphan", false ], [ "Other", false ] ])
  end

  # Imported rows are not validated against each other. A loop must not hang
  # the page or lose the comments in it.
  it "still lists comments whose parents form a loop" do
    a = comment("A", at: 2.hours.ago)
    b = comment("B", at: 1.hour.ago, parent: a)
    a.update_columns(parent_id: b.id)

    expect(thread([ a.reload, b ]).map(&:first)).to contain_exactly("A", "B")
  end

  it "puts a comment with no publish time first" do
    dated = comment("Dated", at: 1.hour.ago)
    undated = comment("Undated", at: nil)

    expect(thread([ dated, undated ]).map(&:first)).to eq([ "Undated", "Dated" ])
  end

  it "returns nothing for no comments" do
    expect(described_class.call([])).to eq([])
  end
end
