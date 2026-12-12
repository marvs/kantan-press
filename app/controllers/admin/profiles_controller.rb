module Admin
  # The signed-in user's own account: the name readers see on posts, and the
  # email and password they sign in with. Three forms, each saving on its own,
  # so changing one never needs the others filled in.
  class ProfilesController < BaseController
    # The same limit as signing in. Both forms check the current password, so
    # without this a stolen session cookie could guess it here as fast as it
    # liked. The display name asks for no password and is not limited.
    #
    # Counted per account rather than the default per IP address: a cookie
    # used from many addresses still shares one count, and behind Cloudflare
    # the IP Rails sees is an edge server that unrelated readers share.
    # require_authentication runs first, so Current.user is always set here.
    rate_limit to: 10, within: 3.minutes, only: %i[ email password ],
               by: -> { Current.user.id },
               with: -> { redirect_to admin_profile_path, alert: "Too many attempts. Wait a few minutes, then try again." }

    before_action :set_user

    # Errors are keyed by form, then by field. Two forms have a current-password
    # field, and an error belongs only under the one that was submitted.
    def show
      @errors = {}
    end

    def update
      if @user.update(display_name: profile_params[:display_name])
        redirect_to admin_profile_path, notice: "Display name saved."
      else
        # @user keeps the refused name, so the form shows what was typed.
        @errors = { "profile" => { "display_name" => @user.errors.full_messages_for(:display_name).first } }
        render :show, status: :unprocessable_content
      end
    end

    def email
      submitted = form_params(:email_change, :email_address, :current_password)
      result = Profiles::ChangeEmail.call(user: @user, email_address: submitted[:email_address],
                                          current_password: submitted[:current_password])

      return redirect_to(admin_profile_path, notice: "Email address changed. Sign in with it from now on.") if result.success?

      @errors = { "email_change" => result.errors }
      @submitted_email = submitted[:email_address]
      render :show, status: :unprocessable_content
    end

    def password
      submitted = form_params(:password_change, :current_password, :password, :password_confirmation)
      result = Profiles::ChangePassword.call(
        user: @user, current_password: submitted[:current_password], password: submitted[:password],
        password_confirmation: submitted[:password_confirmation], keep_session: Current.session
      )

      return redirect_to(admin_profile_path, notice: "Password changed. Any other browser signed in as you has been signed out.") if result.success?

      @errors = { "password_change" => result.errors }
      render :show, status: :unprocessable_content
    end

    private
      def set_user
        @user = Current.user
      end

      def profile_params = form_params(:profile, :display_name)

      # permit keeps only scalars, so a hand-made POST that sends a hash where a
      # string belongs arrives as nil rather than as something to call #strip on.
      def form_params(scope, *fields)
        params.fetch(scope, ActionController::Parameters.new).permit(*fields)
      end
  end
end
