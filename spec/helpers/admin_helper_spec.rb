require "rails_helper"

RSpec.describe AdminHelper do
  describe "#import_summary" do
    def summary(stats) = helper.import_summary(Import.new(stats: stats))

    it "is nil for an import that has not counted anything yet" do
      expect(summary({})).to be_nil
    end

    it "lists what was created, the posts first" do
      expect(summary("categories" => { "created" => 2 }, "media" => { "created" => 5 }, "posts" => { "created" => 4 }))
        .to eq("4 posts, 5 files, 2 topics")
    end

    it "counts one as one" do
      expect(summary("media" => { "created" => 1 }, "categories" => { "created" => 1 })).to eq("1 file, 1 topic")
    end

    # An importer that counts something new must not drop out of the list.
    it "names a kind it does not know as the import does" do
      expect(summary("menus" => { "created" => 3 })).to eq("3 menus")
    end

    it "leaves out kinds where nothing was created" do
      expect(summary("posts" => { "created" => 4 }, "media" => { "created" => 0, "existing" => 9 }))
        .to eq("4 posts")
    end

    it "says nothing new when a re-run only found existing records" do
      expect(summary("posts" => { "existing" => 4 })).to eq("Nothing new")
    end
  end

  # A date is exact, but "yesterday" is what a person says.
  describe "#friendly_time" do
    before { travel_to Time.utc(2026, 5, 20, 12) }

    def words(time) = helper.friendly_time(time)

    it "counts back to last week, then gives the date" do
      expect(words(20.minutes.ago)).to eq("20 minutes ago")
      expect(words(23.hours.ago)).to eq("about 23 hours ago")
      expect(words(1.day.ago)).to eq("yesterday")
      expect(words(47.hours.ago)).to eq("yesterday")
      expect(words(2.days.ago)).to eq("2 days ago")
      expect(words(6.days.ago)).to eq("6 days ago")
      expect(words(7.days.ago)).to eq("last week")
      expect(words(13.days.ago)).to eq("last week")
      expect(words(14.days.ago)).to eq("May 6, 2026")
    end

    # Three minutes past midnight, that text is still only minutes old.
    it "does not say yesterday because the date has changed" do
      travel_to Time.utc(2026, 5, 20, 0, 3)

      expect(words(5.minutes.ago)).to eq("5 minutes ago")
      expect(words(2.hours.ago)).to eq("about 2 hours ago")
    end
  end

  describe "#first_sentence" do
    def sentence(text) = helper.first_sentence(text)

    it "stops at the first full stop, question mark or exclamation mark" do
      expect(sentence("Three pages before the phone. That is the rule.")).to eq("Three pages before the phone.")
      expect(sentence("Is it up to me? Yes.")).to eq("Is it up to me?")
    end

    it "does not stop inside a number, a name or an address" do
      expect(sentence("Ruby 4.0.1 runs on example.com today. Then more.")).to eq("Ruby 4.0.1 runs on example.com today.")
    end

    it "cuts a long one at a word" do
      long = sentence("many words " * 40)

      expect(long).to match(/\Amany words .* (many|words)…\z/)
      expect(long.length).to be <= 140
    end

    it "says so when there is nothing to read yet" do
      expect(sentence("")).to eq("No text yet.")
    end
  end

  describe "#status_dot" do
    it "puts the state in words, and its own when it is given one" do
      expect(helper.status_dot(:running)).to eq(%(<span class="status status-running">Running</span>))
      expect(helper.status_dot(:pending, "Queued")).to eq(%(<span class="status status-pending">Queued</span>))
    end
  end

  # The settings and the profile forms: no record, so the errors come by hand.
  describe "#field_with_note" do
    def field(**options)
      html = nil
      helper.form_with(url: "/", scope: :settings) { |form| html = helper.field_with_note(form, :site_title, "Site title", **options) }
      Nokogiri::HTML5.fragment(html)
    end

    it "names the field, and has a screen reader read the hint with it" do
      input = field(value: "Mine", hint: "Shown on every page.").at_css("input")

      expect(input.to_h).to include("name" => "settings[site_title]", "value" => "Mine", "aria-describedby" => "settings_site_title_note")
      expect(field(hint: "Shown on every page.").at_css("#settings_site_title_note.hint").text).to eq("Shown on every page.")
      expect(field.at_css("label[for=settings_site_title]").text).to eq("Site title")
    end

    it "has the error in place of the hint" do
      refused = field(hint: "Shown on every page.", error: "Site title <b>is too long</b>")

      expect(refused.at_css("input")["aria-invalid"]).to eq("true")
      expect(refused.at_css("#settings_site_title_note.field-error").text).to eq("Site title <b>is too long</b>.")
      expect(refused.text).not_to include("Shown on every page.")
    end

    it "points at no note when it has none" do
      expect(field.at_css("input").to_h.keys).not_to include("aria-describedby", "aria-invalid")
    end
  end

  describe "#admin_icon" do
    it "draws an icon by name, hidden from a screen reader" do
      icon = Nokogiri::HTML5.fragment(helper.admin_icon(:plus)).at_css("svg")

      expect(icon.to_h).to include("viewBox" => "0 0 24 24", "aria-hidden" => "true")
      expect(icon.at_css("path")["d"]).to eq(AdminHelper::ICONS.fetch(:plus))
    end

    it "raises on a name it does not have, rather than drawing nothing" do
      expect { helper.admin_icon(:unicorn) }.to raise_error(KeyError)
    end
  end
end
