class SessionsController < ApplicationController
  layout "sign_in"

  allow_unauthenticated_access only: %i[ show new create ]
  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to new_session_path, alert: "Too many tries. Wait three minutes, then try again." }

  # The form goes to this address, and a browser without a script stays on it
  # after a refused sign-in. When someone opens it again, that is a GET.
  def show = redirect_to(new_session_path)

  def new
  end

  def create
    # to_s: authenticate_by raises when a field is missing, and a hand-made
    # request can leave one out.
    @email_address = params[:email_address].to_s

    if user = User.authenticate_by(email_address: @email_address, password: params[:password].to_s)
      start_new_session_for user
      redirect_to after_authentication_url
    else
      flash.now[:alert] = "That email address and password do not match. Try again."
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end
end
