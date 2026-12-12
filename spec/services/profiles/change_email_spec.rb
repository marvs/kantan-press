require "rails_helper"

RSpec.describe Profiles::ChangeEmail do
  let(:user) { create(:user, email_address: "old@example.com") }

  def change(email_address:, current_password: AuthenticationHelpers::PASSWORD)
    described_class.call(user: user, email_address: email_address, current_password: current_password)
  end

  it "changes the address, normalized, when the current password is right" do
    result = change(email_address: "  New@Example.com ")

    expect(result).to be_success
    expect(user.reload.email_address).to eq("new@example.com")
  end

  it "refuses a wrong current password and keeps the old address" do
    result = change(email_address: "new@example.com", current_password: "wrong")

    expect(result).not_to be_success
    expect(result.errors).to eq("current_password" => "Current password is not correct")
    expect(user.reload.email_address).to eq("old@example.com")
  end

  # has_secure_password checks password_challenge only when it is not nil, so a
  # form posted without the field must not count as "no check needed".
  it "refuses a missing current password rather than skipping the check" do
    [ nil, "" ].each do |missing|
      result = change(email_address: "new@example.com", current_password: missing)

      expect(result.errors).to have_key("current_password")
    end

    expect(user.reload.email_address).to eq("old@example.com")
  end

  it "refuses an address that does not look like one" do
    result = change(email_address: "not-an-email")

    expect(result.errors).to have_key("email_address")
    expect(user.reload.email_address).to eq("old@example.com")
  end

  it "refuses an address another account already uses" do
    create(:user, email_address: "taken@example.com")

    result = change(email_address: "taken@example.com")

    expect(result.errors).to eq("email_address" => "Email address has already been taken")
  end

  # The email is the sign-in name, not a credential, so other browsers stay
  # signed in. Only a password change signs them out.
  it "leaves other sessions signed in" do
    other = user.sessions.create!

    change(email_address: "new@example.com")

    expect(Session.exists?(other.id)).to be(true)
  end

  it "leaves the in-memory user as it was saved after a refusal" do
    change(email_address: "new@example.com", current_password: "wrong")

    expect(user.email_address).to eq("old@example.com")
    expect(user).not_to be_changed
  end
end
