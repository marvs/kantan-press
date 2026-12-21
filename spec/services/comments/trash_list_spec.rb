require "rails_helper"

RSpec.describe Comments::TrashList do
  let(:post_record) { create(:post) }

  def comment(parent: nil, **attributes) = create(:comment, post: post_record, parent: parent, **attributes)
  def trash(comment, at:) = travel_to(at) { Comments::Trash.call(comment) }

  def groups(page: 1, per_page: 10)
    described_class.call(page:, per_page:).groups.map do |group|
      [ group.comment.author_name, group.replies.map { |entry| entry.comment.author_name } ]
    end
  end

  it "groups each trashed thread under its first comment, newest trash first" do
    older = comment(author_name: "Older")
    newer = comment(author_name: "Newer")
    comment(author_name: "Reply", parent: newer)
    comment(author_name: "Kept")
    trash(older, at: 2.days.ago)
    trash(newer, at: 1.day.ago)

    expect(groups).to eq([ [ "Newer", [ "Reply" ] ], [ "Older", [] ] ])
  end

  # Its parent is still on the site, so it heads a group of its own.
  it "lists a reply trashed alone as its own group" do
    parent = comment(author_name: "Parent")
    reply = comment(author_name: "Reply", parent: parent)
    trash(reply, at: 1.hour.ago)

    expect(groups).to eq([ [ "Reply", [] ] ])
  end

  it "keeps a reply trashed before its parent in the parent's group" do
    parent = comment(author_name: "Parent")
    reply = comment(author_name: "Reply", parent: parent)
    trash(reply, at: 2.days.ago)
    trash(parent, at: 1.day.ago)

    expect(groups).to eq([ [ "Parent", [ "Reply" ] ] ])
  end

  it "still lists a parent loop" do
    a = comment(author_name: "A", published_at: 2.hours.ago)
    b = comment(author_name: "B", parent: a, published_at: 1.hour.ago)
    a.update_columns(parent_id: b.id)
    trash(a, at: 1.hour.ago)

    expect(groups.flatten).to contain_exactly("A", "B")
  end

  it "pages by group, so a thread never splits across two pages" do
    first = comment(author_name: "First")
    comment(author_name: "First reply", parent: first)
    second = comment(author_name: "Second")
    trash(first, at: 2.days.ago)
    trash(second, at: 1.day.ago)

    expect(groups(page: 1, per_page: 1)).to eq([ [ "Second", [] ] ])
    expect(groups(page: 2, per_page: 1)).to eq([ [ "First", [ "First reply" ] ] ])
    expect(described_class.call(page: 1, per_page: 1).total_pages).to eq(2)
    expect(groups(page: 3, per_page: 1)).to eq([])
  end

  it "is empty with no trashed comments" do
    comment

    result = described_class.call(page: 1, per_page: 10)

    expect(result.groups).to be_empty
    expect(result.total_pages).to eq(0)
  end
end
