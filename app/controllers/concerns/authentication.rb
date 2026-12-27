module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
    end

    def request_authentication
      session[:return_to_after_authenticating] = address_to_return_to
      redirect_to new_session_path
    end

    # Has to be an address that a browser can open. The address of a button,
    # such as Publish, is not one: it takes a PATCH. The page with that button
    # is. url_from lets no other site in.
    def address_to_return_to
      request.get? || request.head? ? request.url : url_from(request.referer)
    end

    # The admin, not the public home page: everyone with an account here is an
    # admin — there is no reader role — so signing in is something you do in
    # order to work, and the desk is where that starts. A request that was
    # bounced to the login still wins, so you land on the page you were after.
    def after_authentication_url
      session.delete(:return_to_after_authenticating) || admin_root_url
    end

    def start_new_session_for(user)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      Current.session.destroy
      cookies.delete(:session_id)
    end
end
