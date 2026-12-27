require "rails_helper"

RSpec.describe Posts::Related do
  let(:rails) { create(:category, name: "Rails") }
  let(:money) { create(:category, name: "Money") }
  let(:docker) { create(:tag, name: "Docker") }

  def titles(post, **options) = described_class.call(post, **options).map(&:title)

  def create_post(title, day, **attributes)
    create(:post, title: title, published_at: Time.utc(2020, 6, day), **attributes)
  end

  it "puts the posts that share the most categories and tags first" do
    post = create_post("This one", 10, categories: [ rails, money ], tags: [ docker ])
    create_post("Shares nothing", 9)
    create_post("Shares one", 11, categories: [ rails ])
    create_post("Shares three", 1, categories: [ rails, money ], tags: [ docker ])
    create_post("Shares two", 2, categories: [ rails ], tags: [ docker ])

    expect(titles(post, limit: 4)).to eq([ "Shares three", "Shares two", "Shares one", "Shares nothing" ])
  end

  # Nearest rather than newest: an old post is often one part of a series, and
  # the parts on either side of it are the ones to read next.
  it "puts the nearest in date first among posts that share as much" do
    post = create_post("Part 2", 10, categories: [ rails ])
    create_post("Much later", 28, categories: [ rails ])
    create_post("Part 1", 8, categories: [ rails ])
    create_post("Part 3", 13, categories: [ rails ])

    expect(titles(post)).to eq([ "Part 1", "Part 3" ])
  end

  it "puts the newer first when two are as near" do
    post = create_post("This one", 10, categories: [ rails ])
    create_post("Same day, first", 12, categories: [ rails ])
    create_post("Same day, second", 12, categories: [ rails ])

    expect(titles(post)).to eq([ "Same day, second", "Same day, first" ])
  end

  it "still finds posts for one with no category and no tag" do
    post = create_post("This one", 10)
    create_post("Near", 11)
    create_post("Far", 20)

    expect(titles(post)).to eq([ "Near", "Far" ])
  end

  it "never offers the post itself, a draft, a scheduled post or a page" do
    post = create_post("This one", 10, categories: [ rails ])
    create(:post, :draft, title: "Draft", categories: [ rails ])
    create(:post, :scheduled, title: "Scheduled", categories: [ rails ])
    create(:post, :page, title: "A page", categories: [ rails ])
    create_post("The only other", 20)

    expect(titles(post)).to eq([ "The only other" ])
  end

  # The Preview button shows a post that is not saved. The saved copy of the
  # same post would share every category with it, and come first.
  it "has nothing to offer for a post that is not saved" do
    create_post("Saved copy", 10, categories: [ rails ])

    expect(titles(build(:post, title: "Unsaved copy", categories: [ rails ]))).to eq([])
  end
end
