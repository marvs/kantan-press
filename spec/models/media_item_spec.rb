require "rails_helper"

RSpec.describe MediaItem do
  def item(key, **attributes) = create(:media_item, :stored, key: "wp-content/uploads/#{key}", **attributes)

  # The import gives every row the date of the import, so created_at says nothing
  # about when an imported file was new. Its key does.
  describe ".recent" do
    it "puts the newest month first, by the month in the key" do
      imported = Time.utc(2026, 8, 9)
      items = [ "2024/12/a.png", "2026/05/b.png", "2025/01/c.png" ].map { |key| item(key, created_at: imported) }

      expect(described_class.recent).to eq(items.values_at(1, 2, 0))
    end

    it "puts the newest row first within a month" do
      older = item("2026/05/z.png", created_at: 2.days.ago)
      newest = item("2026/05/a.png", created_at: 1.hour.ago)
      same_time = item("2026/05/m.png", created_at: newest.created_at)

      expect(described_class.recent).to eq([ same_time, newest, older ])
    end

    it "gives a key with no month the month of its row" do
      june = create(:media_item, key: "files/a.png", created_at: Time.utc(2026, 6, 15))
      may, july = item("2026/05/b.png"), item("2026/07/c.png")

      expect(described_class.recent).to eq([ july, june, may ])
    end
  end

  describe "#month" do
    it "comes from the key, and from the row where the key has none" do
      expect(item("2025/01/photo.png").month).to eq(Date.new(2025, 1))
      expect(item("2025/13/photo.png", created_at: Time.utc(2026, 6, 15)).month).to eq(Date.new(2026, 6))
      expect(create(:media_item, key: "photo.png", created_at: Time.utc(2026, 6, 15)).month).to eq(Date.new(2026, 6))
    end

    # The order of the list reads the same date in SQL, which knows only UTC. In
    # the site's own time zone, July would stand among the files of June.
    it "is the month that the order goes by, in any time zone" do
      Time.use_zone("Asia/Manila") do
        expect(create(:media_item, key: "photo.png", created_at: Time.utc(2026, 6, 30, 20)).month).to eq(Date.new(2026, 6))
      end
    end
  end

  describe "#dimensions" do
    it "is the width and the height, or nothing without both" do
      expect(described_class.new(width: 1920, height: 1080).dimensions).to eq("1920 × 1080")
      expect(described_class.new(width: 1920).dimensions).to be_nil
      expect(described_class.new.dimensions).to be_nil
    end
  end
end
