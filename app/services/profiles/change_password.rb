module Profiles
  # Changes the signed-in user's password after checking the current one, then
  # signs out every other session of theirs. Whoever is changing a password may
  # be doing it because they think someone else knows the old one, so a session
  # that person opened must not outlive the change. The session that made the
  # change stays signed in.
  class ChangePassword
    Result = Struct.new(:errors, keyword_init: true) do
      def success? = errors.empty?
    end

    def self.call(...) = new(...).call

    def initialize(user:, current_password:, password:, password_confirmation:, keep_session:)
      @user = user
      @current_password = current_password
      @password = password.to_s
      @password_confirmation = password_confirmation
      @keep_session = keep_session
    end

    def call
      # has_secure_password ignores an empty string rather than rejecting it,
      # so without this an empty form would save, report success, and leave
      # the old password in place.
      return Result.new(errors: { "password" => "New password can't be blank" }) if @password.empty?

      # One transaction, so a failure to sign the other sessions out undoes the
      # password change rather than leaving them signed in under a new password.
      saved = User.transaction do
        @user.update(
          password: @password,
          # Both default to "skip the check" when nil, so nil becomes "".
          password_confirmation: @password_confirmation.to_s,
          password_challenge: @current_password.to_s
        ).tap { |ok| sign_out_other_sessions if ok }
      end

      return Result.new(errors: {}) if saved

      errors = errors_by_field
      # The caller re-renders a page with this same object; leave it holding
      # the saved digest, not the refused one.
      @user.restore_attributes
      Result.new(errors: errors)
    end

    private
      def sign_out_other_sessions
        @user.sessions.where.not(id: @keep_session.id).destroy_all
      end

      def errors_by_field
        @user.errors.each_with_object({}) do |error, errors|
          case error.attribute
          when :password_challenge
            errors["current_password"] ||= ChangeEmail::WRONG_PASSWORD
          when :password_confirmation
            errors["password_confirmation"] ||= "The new passwords don't match. Type the same one in both fields"
          when :password
            errors["password"] ||= "New #{error.full_message.downcase_first}"
          else
            errors[error.attribute.to_s] ||= error.full_message
          end
        end
      end
  end
end
