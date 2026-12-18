require "rails_helper"

# Action Cable is mounted at /cable in production even though no channel uses
# it yet, so the connection is a way in that has to turn strangers away.
RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user) { create(:user) }
  let(:session_record) { user.sessions.create!(user_agent: "spec", ip_address: "127.0.0.1") }

  it "identifies the signed-in user from the session cookie" do
    cookies.signed[:session_id] = session_record.id

    connect "/cable"

    expect(connection.current_user).to eq(user)
  end

  it "rejects a connection with no session cookie" do
    expect { connect "/cable" }.to have_rejected_connection
  end

  it "rejects a cookie naming a session that has ended" do
    cookies.signed[:session_id] = session_record.id
    session_record.destroy

    expect { connect "/cable" }.to have_rejected_connection
  end

  # An unsigned cookie is one the client wrote itself, so it proves nothing.
  it "rejects a session id that was not signed by the app" do
    cookies[:session_id] = session_record.id

    expect { connect "/cable" }.to have_rejected_connection
  end
end
