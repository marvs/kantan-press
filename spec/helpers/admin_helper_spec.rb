require "rails_helper"

RSpec.describe AdminHelper do
  describe "#import_summary" do
    def summary(stats) = helper.import_summary(Import.new(stats: stats))

    it "is a dash for an import that has not produced stats yet" do
      expect(summary({})).to eq("—")
    end

    it "lists what was created, in a stable order" do
      expect(summary("tags" => { "created" => 3 }, "posts" => { "created" => 4 }))
        .to eq("4 posts, 3 tags")
    end

    it "leaves out kinds where nothing was created" do
      expect(summary("posts" => { "created" => 4 }, "media" => { "created" => 0, "existing" => 9 }))
        .to eq("4 posts")
    end

    it "says nothing new when a re-run only found existing records" do
      expect(summary("posts" => { "existing" => 4 })).to eq("nothing new")
    end
  end

  describe "#selected_first" do
    it "moves the selected records to the top, keeping each group's order" do
      a, b, c, d = Array.new(4) { |n| Struct.new(:id).new(n + 1) }

      expect(helper.selected_first([ a, b, c, d ], [ 4, 2 ])).to eq([ b, d, a, c ])
    end
  end

  describe "#status_pill" do
    it "renders a humanized label with a status class" do
      expect(helper.status_pill(:pending)).to eq(%(<span class="pill pill-pending">Pending</span>))
    end
  end

  describe "#admin_nav_class" do
    it "marks the current section active" do
      allow(helper).to receive(:controller_name).and_return("posts")

      expect(helper.admin_nav_class("posts")).to eq("active")
      expect(helper.admin_nav_class("comments")).to be_nil
    end
  end
end
