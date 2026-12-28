require "rails_helper"

RSpec.describe KantanPress::TimeZones do
  describe ".names" do
    it "has the cities that Rails leaves out of its own list" do
      expect(described_class.names).to include("Asia/Manila", "Europe/London", "America/Argentina/Buenos_Aires", "UTC")
    end

    # The data has more ways to write a zone. "Etc/GMT-8" is the zone eight hours
    # ahead of GMT, so nobody who looks for theirs would pick the right one.
    it "has places only, and UTC" do
      expect(TZInfo::Timezone.all_identifiers).to include("Etc/GMT-8", "Etc/UTC")
      expect(described_class.names.grep_v(%r{\A(?:Africa|America|Antarctica|Arctic|Asia|Atlantic|Australia|Europe|Indian|Pacific)/})).to eq([ "UTC" ])
    end

    it "has no name that the app cannot use" do
      expect(described_class.names.reject { |name| ActiveSupport::TimeZone[name] }).to be_empty
    end
  end

  describe ".place" do
    it "is the city as people write it, and what tells it from another one" do
      { "Asia/Manila" => "Manila", "America/New_York" => "New York", "America/Port-au-Prince" => "Port-au-Prince",
        "America/Argentina/Buenos_Aires" => "Buenos Aires, Argentina", "UTC" => "UTC" }.each do |name, place|
        expect(described_class.place(name)).to eq(place)
      end
    end

    # KANTAN_TIME_ZONE can have any name that the data knows.
    it "is the name itself where that is not a place" do
      expect(described_class.place("Etc/GMT-8")).to eq("Etc/GMT-8")
      expect(described_class.place("Singapore")).to eq("Singapore")
    end
  end
end
