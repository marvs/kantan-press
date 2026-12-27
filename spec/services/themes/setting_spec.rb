require "rails_helper"

RSpec.describe Themes::Setting do
  def setting(**attributes) = described_class.new(attributes)

  let(:color) { setting(key: "accent", type: "color", default: "#1D4ED8") }
  let(:select) do
    setting(key: "layout", type: "select", default: "wide",
            options: [ { value: "wide", label: "Wide" }, { value: "narrow" } ])
  end
  let(:boolean) { setting(key: "show_tags", type: "boolean", default: "true") }

  describe "reading the manifest entry" do
    it "accepts string or symbol keys" do
      expect(described_class.new("key" => "accent", "type" => "color").key).to eq("accent")
    end

    it "humanizes the key when there is no label" do
      expect(setting(key: "show_tags", type: "boolean").label).to eq("Show tags")
    end

    it "takes options as value/label pairs, or as bare strings" do
      bare = setting(key: "layout", type: "select", options: %w[wide narrow])

      expect(select.options.map(&:to_a)).to eq([ %w[wide Wide], %w[narrow narrow] ])
      expect(bare.options.map(&:to_a)).to eq([ %w[wide wide], %w[narrow narrow] ])
    end
  end

  # Swatches: colours the theme suggests. Any other colour is still allowed.
  describe "the options of a colour" do
    let(:swatches) do
      setting(key: "accent", type: "color", default: "#57ad68", options: [ { value: "#57AD68", label: "Green" }, "#3f7fc4" ])
    end

    it "are named colours, in the form a saved colour has" do
      expect(swatches.options.map(&:to_a)).to eq([ [ "#57ad68", "Green" ], [ "#3f7fc4", "#3f7fc4" ] ])
      expect(swatches.errors).to be_empty
    end

    it "do not limit the colour" do
      expect(swatches.valid_value?("#000000")).to be(true)
    end

    it "must be colours themselves, because they go into the admin's own CSS" do
      errors = setting(key: "accent", type: "color", default: "#57ad68", options: [ "red; } body { display: none" ]).errors

      expect(errors).to include(/accent: option "red; } body { display: none" must be a #rrggbb colour/)
    end
  end

  describe "#preview" do
    it "is the page that shows the setting, home or post" do
      expect(setting(key: "cover", type: "boolean", preview: "post").preview).to eq("post")
      expect(setting(key: "cover", type: "boolean", preview: "home").preview).to eq("home")
    end

    # Not an error: a theme can be written for a later version of the app.
    it "is nothing for a page it does not know" do
      expect(setting(key: "cover", type: "boolean", preview: "archive").preview).to be_nil
      expect(setting(key: "cover", type: "boolean").preview).to be_nil
    end
  end

  describe "#default" do
    it "normalizes a colour to lower case" do
      expect(color.default).to eq("#1d4ed8")
    end

    it "casts a boolean, and treats a missing one as false" do
      expect(boolean.default).to be(true)
      expect(setting(key: "show_tags", type: "boolean").default).to be(false)
    end

    it "uses the first option when a select has no default" do
      expect(setting(key: "layout", type: "select", options: %w[wide narrow]).default).to eq("wide")
    end
  end

  # These values are interpolated into CSS by the theme's layout, so this is
  # the check that keeps a saved setting from becoming CSS or markup.
  describe "#valid_value?" do
    it "accepts a #rrggbb colour in either case" do
      expect(color.valid_value?("#a1b2c3")).to be(true)
      expect(color.valid_value?(" #A1B2C3 ")).to be(true)
    end

    it "rejects anything else as a colour" do
      [ "red", "#abc", "#a1b2c3ff", "#a1b2c3; } body { display: none", "", nil ].each do |value|
        expect(color.valid_value?(value)).to be(false), "#{value.inspect} was accepted as a colour"
      end
    end

    it "accepts only a declared option for a select" do
      expect(select.valid_value?("narrow")).to be(true)
      expect(select.valid_value?("wide</style><script>")).to be(false)
      expect(select.valid_value?("Wide")).to be(false)
    end

    it "accepts the ways a form submits a boolean" do
      %w[1 0 true false].each { |value| expect(boolean.valid_value?(value)).to be(true) }
    end

    it "rejects a missing boolean" do
      expect(boolean.valid_value?(nil)).to be(false)
    end

    it "accepts nothing for a type it does not know" do
      expect(setting(key: "font", type: "text").valid_value?("Georgia")).to be(false)
    end
  end

  describe "#errors" do
    it "is empty for a well-formed setting" do
      expect([ color, select, boolean ].flat_map(&:errors)).to be_empty
    end

    it "rejects a key that is not a plain identifier" do
      expect(setting(key: "Accent-Colour", type: "color", default: "#000000").errors)
        .to include(/"Accent-Colour" is not a valid identifier/)
    end

    it "rejects an unsupported type" do
      expect(setting(key: "font", type: "text").errors).to include(/unsupported type "text"/)
    end

    it "rejects a select with no options" do
      expect(setting(key: "layout", type: "select").errors).to include(/needs at least one option/)
    end

    it "rejects a select whose default is not one of its options" do
      errors = setting(key: "layout", type: "select", default: "full", options: %w[wide narrow]).errors

      expect(errors).to include(/default "full" is not one of its options/)
    end

    it "rejects a colour whose default is not a colour" do
      expect(setting(key: "accent", type: "color", default: "blue").errors).to include(/must be a #rrggbb colour/)
    end
  end
end
