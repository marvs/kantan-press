# Required here, not left to chance: WebMock loads net/http in the test suite,
# so without this line every spec passes and the running app raises NameError.
require "net/http"

module Comments
  # Asks Cloudflare whether the token a Turnstile widget put in the comment
  # form is genuine. True or false, never an exception: the form decides what
  # to tell the reader.
  #
  # Fails closed. A timeout, a network error or a reply that is not JSON is a
  # failed check, so a Cloudflare outage stops comments rather than letting
  # them through unchecked.
  #
  # No remoteip is sent. Behind Cloudflare, Rails sees an edge server as the
  # client, and the field is optional.
  class TurnstileVerifier
    VERIFY_URL = URI("https://challenges.cloudflare.com/turnstile/v0/siteverify")

    # Cloudflare's own limit on a token. Anything longer is not one of theirs.
    MAX_TOKEN_LENGTH = 2048
    TIMEOUT = 5

    # An answer from Cloudflare that is not a verdict: an error status, or JSON
    # that is not an object. Raised and rescued inside .call only.
    class VerifyError < StandardError; end
    private_constant :VerifyError

    def self.call(token) = new(token, KantanPress::Config.turnstile_secret_key).call

    def initialize(token, secret_key)
      # A hand-made POST can send the field as an array or a hash.
      @token = token.is_a?(String) ? token : ""
      @secret_key = secret_key
    end

    def call
      return false if @token.empty? || @token.length > MAX_TOKEN_LENGTH || @secret_key.blank?

      result = siteverify
      return true if result["success"] == true

      Rails.logger.info("Turnstile refused a comment: #{Array(result["error-codes"]).join(", ")}")
      false
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, EOFError,
           OpenSSL::SSL::SSLError, JSON::ParserError, VerifyError => e
      Rails.logger.warn("Turnstile check failed, comment refused: #{e.class}: #{e.message}")
      false
    end

    private
      def siteverify
        response = Net::HTTP.start(VERIFY_URL.host, VERIFY_URL.port, use_ssl: true,
                                   open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
          http.post(VERIFY_URL.path, URI.encode_www_form(secret: @secret_key, response: @token),
                    "Content-Type" => "application/x-www-form-urlencoded")
        end
        raise VerifyError, "#{response.code} from siteverify" unless response.is_a?(Net::HTTPSuccess)

        result = JSON.parse(response.body)
        raise VerifyError, "siteverify answered #{result.class}, not an object" unless result.is_a?(Hash)

        result
      end
  end
end
