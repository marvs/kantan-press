require "rails_helper"

RSpec.describe Posts::Unfinished do
  let(:user) { create(:user) }

  def unfinished(limit: 3) = described_class.call(user: user, limit: limit)
  def titles(**) = unfinished(**).map { |item| item.post.title }

  it "has drafts, posts with unsaved changes and posts not created yet, the last edited first" do
    create(:post, :draft, title: "Draft", updated_at: 3.hours.ago)
    live = create(:post, title: "Saved title", updated_at: 1.year.ago)
    create(:post, title: "Published, and nothing to go on with")
    create(:post_autosave, user: user, post: live, fields: { "content" => "<p>Typed.</p>" }, updated_at: 1.hour.ago)
    create(:post_autosave, user: user, token: PostAutosave.new_token, fields: { "title" => "New" }, updated_at: 2.hours.ago)

    items = unfinished

    expect(items.map { |item| item.post.title }).to eq([ "Saved title", "New", "Draft" ])
    expect(items.map(&:created?)).to eq([ true, false, true ])
    expect(items.map { |item| item.autosave.present? }).to eq([ true, true, false ])
    expect(items.map(&:edited_at)).to eq([ PostAutosave.first.updated_at, PostAutosave.last.updated_at, Post.draft.sole.updated_at ])
  end

  it "shows what was typed, and a draft with unsaved changes once" do
    draft = create(:post, :draft, title: "Saved title", content: "Saved text")
    create(:post_autosave, user: user, post: draft, fields: { "title" => "Typed title", "content" => "Typed text" })

    expect(unfinished.sole.post).to have_attributes(id: draft.id, title: "Typed title", content: "Typed text")
    expect(draft.reload.title).to eq("Saved title")
  end

  it "stops at the limit" do
    4.times { |n| create(:post, :draft, title: "Draft #{n}", updated_at: n.days.ago) }

    expect(titles(limit: 2)).to eq([ "Draft 0", "Draft 1" ])
  end

  # A draft is in the list below the cards. A post that is not created yet is
  # nowhere else, so leaving one out would lose it.
  it "leaves out no post that is not created yet, however old" do
    3.times { |n| create(:post, :draft, title: "Draft #{n}", updated_at: n.days.ago) }
    2.times { |n| create(:post_autosave, user: user, token: PostAutosave.new_token, fields: { "title" => "New #{n}" }, updated_at: (n + 1).months.ago) }

    expect(titles).to eq([ "Draft 0", "Draft 1", "Draft 2", "New 0", "New 1" ])
  end

  it "has nothing of another author's" do
    create(:post_autosave, user: create(:user), token: PostAutosave.new_token)
    create(:post_autosave, user: create(:user), post: create(:post))

    expect(unfinished).to be_empty
  end

  it "asks the database the same few questions however many there are" do
    fill = lambda do
      create(:post, :draft, categories: [ create(:category) ])
      create(:post_autosave, user: user, post: create(:post), fields: { "title" => "Typed", "category_ids" => [ create(:category).id.to_s ] })
    end
    fill.call
    few = queries { unfinished(limit: 50) }

    4.times { fill.call }

    expect(queries { unfinished(limit: 50) }).to eq(few)
    expect(few).to be <= 3
  end

  def queries(&)
    count = 0
    ActiveSupport::Notifications.subscribed(->(event) { count += 1 unless event.payload[:name] == "SCHEMA" }, "sql.active_record", &)
    count
  end
end
