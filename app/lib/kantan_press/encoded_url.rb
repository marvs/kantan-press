module KantanPress
  # URI.parse for a URL that may contain raw non-ASCII characters.
  #
  # WordPress keeps accented letters in upload filenames and writes the URL
  # into post content as-is ("…/pexels-gantas-vaičiulėnas-4323761.jpg"), but
  # URI.parse refuses anything that is not ASCII. A browser percent-encodes
  # such characters as UTF-8 before it sends the request, so this does the
  # same and then parses. ASCII is left exactly as it was, existing escapes
  # included, so an already-encoded URL parses to the same URI as its raw form.
  module EncodedUrl
    NON_ASCII = /[^\x00-\x7F]+/n

    module_function

    def call(url) = URI.parse(encode(url))

    # Works on the bytes rather than the characters, so a header value that
    # arrives as binary is encoded the same as a UTF-8 string.
    def encode(url)
      encoded = url.to_s.b.gsub(NON_ASCII) { |bytes| bytes.each_byte.map { |byte| format("%%%02X", byte) }.join }
      encoded.force_encoding(Encoding::UTF_8)
    end
  end
end
