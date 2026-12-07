require "rails_helper"

RSpec.describe Import do
  def build_import(**attributes) = described_class.new({ filename: "export.xml", source_path: "/tmp/export.xml" }.merge(attributes))

  it { is_expected.to validate_presence_of(:filename) }
  it { is_expected.to validate_presence_of(:source_path) }

  it "starts out pending" do
    expect(build_import).to be_pending
  end

  it "rejects a status it does not know instead of raising" do
    import = build_import(status: "exploded")

    expect(import).not_to be_valid
    expect(import.errors[:status]).to be_present
  end

  describe "#duration" do
    it "is the time between start and finish" do
      import = build_import(started_at: Time.utc(2026, 5, 9, 12, 0, 0), finished_at: Time.utc(2026, 5, 9, 12, 0, 42))

      expect(import.duration).to eq(42)
    end

    it "is nil until the import has both started and finished" do
      expect(build_import.duration).to be_nil
      expect(build_import(started_at: Time.current).duration).to be_nil
    end
  end

  describe "#counts_for" do
    it "returns the tallies for one kind of record" do
      import = build_import(stats: { "posts" => { "created" => 4, "failed" => 1 } })

      expect(import.counts_for(:posts)).to eq("created" => 4, "failed" => 1)
    end

    it "returns an empty hash for a kind the import never touched" do
      expect(build_import.counts_for(:tags)).to eq({})
    end
  end

  describe ".recent" do
    it "puts the newest first" do
      older = build_import.tap { |import| import.update!(created_at: 2.days.ago) }
      newer = build_import.tap(&:save!)

      expect(described_class.recent).to eq([ newer, older ])
    end
  end
end
