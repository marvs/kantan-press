require "rails_helper"

RSpec.describe Profiles::ChangePassword do
  let(:user) { create(:user) }
  let(:current_session) { user.sessions.create! }

  def change(password: "a-brand-new-password", password_confirmation: password,
             current_password: AuthenticationHelpers::PASSWORD)
    described_class.call(user: user, current_password: current_password, password: password,
                         password_confirmation: password_confirmation, keep_session: current_session)
  end

  it "changes the password when the current one is right" do
    result = change

    expect(result).to be_success
    expect(User.authenticate_by(email_address: user.email_address, password: "a-brand-new-password")).to eq(user)
    expect(User.authenticate_by(email_address: user.email_address, password: AuthenticationHelpers::PASSWORD)).to be_nil
  end

  it "signs out every other session and keeps the one that made the change" do
    others = Array.new(2) { user.sessions.create! }
    someone_else = create(:user).sessions.create!

    change

    expect(Session.where(id: others.map(&:id))).to be_empty
    expect(Session.exists?(current_session.id)).to be(true)
    expect(Session.exists?(someone_else.id)).to be(true)
  end

  it "refuses a wrong current password, and signs nobody out" do
    other = user.sessions.create!

    result = change(current_password: "wrong")

    expect(result.errors).to eq("current_password" => "Current password is not correct")
    expect(user.reload.authenticate(AuthenticationHelpers::PASSWORD)).to be_truthy
    expect(Session.exists?(other.id)).to be(true)
  end

  # has_secure_password checks password_challenge only when it is not nil.
  it "refuses a missing current password rather than skipping the check" do
    result = change(current_password: nil)

    expect(result.errors).to have_key("current_password")
    expect(user.reload.authenticate(AuthenticationHelpers::PASSWORD)).to be_truthy
  end

  # has_secure_password ignores an empty string, so without this check an empty
  # form would report success and change nothing.
  it "refuses a blank new password instead of quietly keeping the old one" do
    result = change(password: "")

    expect(result.errors).to eq("password" => "New password can't be blank")
  end

  it "refuses a confirmation that does not match" do
    result = change(password_confirmation: "something-else")

    expect(result.errors).to have_key("password_confirmation")
    expect(user.reload.authenticate(AuthenticationHelpers::PASSWORD)).to be_truthy
  end

  # bcrypt reads only the first 72 bytes, so Rails refuses anything longer
  # rather than silently ignoring the rest of it.
  it "refuses a password longer than bcrypt can use" do
    result = change(password: "a" * 73)

    expect(result.errors).to have_key("password")
  end

  it "leaves the in-memory user as it was saved after a refusal" do
    change(current_password: "wrong")

    expect(user).not_to be_changed
  end
end
