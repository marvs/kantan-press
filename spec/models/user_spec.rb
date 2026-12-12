require "rails_helper"

RSpec.describe User do
  describe "#byline" do
    it "uses the display name when there is one" do
      user = build(:user, email_address: "marvin@example.com", display_name: "Marvin Baltazar")

      expect(user.byline).to eq("Marvin Baltazar")
    end

    # What every post showed before display names existed, so a site that never
    # fills one in keeps the bylines it had.
    it "falls back to the part of the email before the @" do
      user = build(:user, email_address: "marvin@example.com", display_name: nil)

      expect(user.byline).to eq("marvin")
    end
  end

  describe "display name" do
    it "is stripped, and a blank one is stored as nil" do
      expect(build(:user, display_name: "  Marvin  ").display_name).to eq("Marvin")
      expect(build(:user, display_name: "   ").display_name).to be_nil
    end

    it "is at most 100 characters" do
      expect(build(:user, display_name: "a" * 100)).to be_valid

      user = build(:user, display_name: "a" * 101)

      expect(user).not_to be_valid
      expect(user.errors[:display_name]).to be_present
    end
  end

  describe "email address" do
    it "is required" do
      user = build(:user, email_address: " ")

      expect(user).not_to be_valid
      expect(user.errors[:email_address]).to eq([ "can't be blank" ])
    end

    it "must look like an email address" do
      user = build(:user, email_address: "not-an-email")

      expect(user).not_to be_valid
      expect(user.errors[:email_address]).to be_present
    end

    # The unique index already refuses a duplicate. The validation turns that
    # into a form error rather than a 500 from ActiveRecord::RecordNotUnique.
    it "cannot be one another account uses, whatever its case" do
      create(:user, email_address: "taken@example.com")

      user = build(:user, email_address: "TAKEN@example.com")

      expect(user).not_to be_valid
      expect(user.errors[:email_address]).to include("has already been taken")
    end
  end
end
