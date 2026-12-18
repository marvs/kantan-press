module Profiles
  # Changes the signed-in user's email address, which is also their sign-in
  # name. It asks for the current password first, so a browser left signed in
  # is not enough to take the account over.
  #
  # Other sessions stay signed in: the address is a name, not a credential.
  # Profiles::ChangePassword is the one that signs them out.
  class ChangeEmail
    Result = Struct.new(:errors, keyword_init: true) do
      def success? = errors.empty?
    end

    WRONG_PASSWORD = "Current password is not correct".freeze

    def self.call(...) = new(...).call

    def initialize(user:, email_address:, current_password:)
      @user = user
      @email_address = email_address.to_s
      @current_password = current_password
    end

    def call
      # password_challenge is has_secure_password's own re-authentication: on
      # save it must match the digest as it was before the save. It is checked
      # only when it is not nil, so a missing field becomes "" and fails rather
      # than skipping the check.
      if @user.update(email_address: @email_address, password_challenge: @current_password.to_s)
        Result.new(errors: {})
      else
        errors = errors_by_field
        # The caller re-renders a page with this same object; leave it holding
        # what is saved, not the address that was refused.
        @user.restore_attributes
        Result.new(errors: errors)
      end
    end

    private
      def errors_by_field
        @user.errors.each_with_object({}) do |error, errors|
          if error.attribute == :password_challenge
            errors["current_password"] ||= WRONG_PASSWORD
          else
            errors[error.attribute.to_s] ||= error.full_message
          end
        end
      end
  end
end
