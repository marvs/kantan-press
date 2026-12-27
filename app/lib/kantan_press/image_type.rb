module KantanPress
  # What kind of image a file is, read from its own bytes. The name of an
  # upload and the type sent with it come from whoever uploads it, so neither is
  # evidence: a page called photo.png, served back as image/png, is stored XSS.
  #
  # Returns the content type, or nil for a file that is none of these.
  module ImageType
    # How a file of each type starts. AVIF shares its container with HEIC and
    # MP4: after "ftyp" comes a list of brands, four bytes each, and one of the
    # first of them names the format.
    SIGNATURES = {
      "image/jpeg" => /\A\xFF\xD8\xFF/n,
      "image/png" => /\A\x89PNG\r\n\x1A\n/n,
      "image/gif" => /\AGIF8[79]a/n,
      "image/webp" => /\ARIFF.{4}WEBP/mn,
      "image/avif" => /\A.{4}ftyp(?:.{4}){0,15}?avi[fs]/mn
    }.freeze

    LONGEST_SIGNATURE = 72

    module_function

    def call(bytes)
      start = bytes.byteslice(0, LONGEST_SIGNATURE).b

      SIGNATURES.find { |_, signature| signature.match?(start) }&.first || ("image/svg+xml" if svg?(bytes))
    end

    # Parsed rather than pattern-matched: an SVG is executable content, and "does
    # it contain <svg" is satisfied by an HTML page that merely mentions one.
    def svg?(bytes)
      Nokogiri::XML(bytes) { |config| config.nonet.strict }.root&.name == "svg"
    rescue Nokogiri::XML::SyntaxError
      false
    end
  end
end
