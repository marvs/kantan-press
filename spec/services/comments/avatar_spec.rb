require "rails_helper"

RSpec.describe Comments::Avatar do
  def initials(name) = described_class.call(name).initials
  def hue(name) = described_class.call(name).hue

  describe "initials" do
    it "takes the first letter of a one-word name" do
      expect(initials("ana")).to eq("A")
    end

    it "takes the first letters of the first and last words" do
      expect(initials("Marvin Baltazar")).to eq("MB")
      expect(initials("Mary Ann Smith")).to eq("MS")
    end

    it "ignores extra spaces" do
      expect(initials("  marvin   baltazar  ")).to eq("MB")
    end

    it "keeps accents and non-Latin letters" do
      expect(initials("Émile Zola")).to eq("ÉZ")
      expect(initials("山田 太郎")).to eq("山太")
    end

    # A decomposed é is two code points; the initial must keep both.
    it "takes a whole letter, accent included" do
      expect(initials("e\u0301mile")).to eq("E\u0301")
    end

    it "skips symbols, and keeps a leading digit" do
      expect(initials("@marvs")).to eq("M")
      expect(initials("42 Wallaby")).to eq("4W")
    end

    it "is A for a blank name, which shows as Anonymous" do
      expect(initials(nil)).to eq("A")
      expect(initials("   ")).to eq("A")
    end

    it "is ? for a name with no letters or digits" do
      expect(initials("!!!")).to eq("?")
    end
  end

  describe "hue" do
    it "is a whole number of degrees" do
      expect(hue("Ana")).to be_an(Integer).and(be_between(0, 359))
    end

    it "is the same for the same name, in any case and spacing" do
      expect(hue("Ana")).to eq(hue(" ana "))
    end

    it "differs between names, most of the time" do
      hues = %w[Ana Marvin Jo Lee Sam Kim Pat Alex].map { |name| hue(name) }

      expect(hues.uniq.size).to be > 4
    end

    it "is the same for every blank name" do
      expect(hue(nil)).to eq(hue(""))
    end
  end
end
