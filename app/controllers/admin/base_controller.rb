module Admin
  # Everything under /admin requires a signed-in user. The public site
  # controllers opt out of authentication individually.
  class BaseController < ApplicationController
    layout "admin"

    helper_method :page_params, :as_sentence

    private
      # A script that is sent to the sign-in page gets that page as its answer,
      # and "200 OK" with it.
      def request_authentication
        return super unless request.format.json?

        render json: { error: "You are signed out. Sign in again in another tab, then try again." }, status: :unauthorized
      end

      # A service words an error as Rails does, with no capital and no full stop.
      # Where it stands alone, it is a sentence. It can start with the name of a
      # file or a setting, which keeps its case: Templates/index.liquid is another
      # file. Such a name has more than letters in it.
      def as_sentence(error)
        starts_with_name = error[/\A\S*/].match?(/[^[:alpha:]]/)

        "#{starts_with_name ? error : error.upcase_first}."
      end

      # Where the admin is in a list. permit drops a hand-made status[]=draft,
      # which would otherwise reach code that expects text.
      def page_params = params.permit(:page, :q, :status).to_h.symbolize_keys
  end
end
