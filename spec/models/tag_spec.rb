require "rails_helper"

RSpec.describe Tag do
  describe ".from_names" do
    def names(list) = described_class.from_names(list).map(&:name)

    it "reads a comma-separated list in order, without the blanks" do
      expect(names("Ruby, Local LLMs, ,  ")).to eq([ "Ruby", "Local LLMs" ])
      expect(described_class.from_names(nil)).to be_empty
    end

    it "gives the existing tag where there is one, and saves nothing" do
      ruby = create(:tag, name: "Ruby")

      tags = described_class.from_names("ruby, Kamal")

      expect(tags.first).to eq(ruby)
      expect(tags.last).to be_new_record.and have_attributes(name: "Kamal", slug: "kamal")
      expect(described_class.count).to eq(1)
    end

    it "gives a tag typed twice once" do
      expect(names("Kamal, kamal, 日本, 日本")).to eq([ "Kamal", "日本" ])
    end

    # A slug is made of a to z and digits, so these names give none.
    it "leaves the slug blank on a name that has nothing to make one from" do
      expect(described_class.from_names("日本, ☕").map(&:slug)).to all(be_blank)
    end

    # WordPress lets the author choose a tag's slug, so an import can bring one.
    it "finds such a tag by its name when it exists already" do
      japan = create(:tag, name: "日本", slug: "japan")

      expect(described_class.from_names("日本")).to eq([ japan ])
    end
  end
end
