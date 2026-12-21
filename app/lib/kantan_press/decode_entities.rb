module KantanPress
  # Decodes HTML entities and keeps tags as text: "Tom &amp; Jerry" becomes
  # "Tom & Jerry", and "<b>" stays "<b>". For text that someone stored
  # HTML-escaped and that a page escapes again on output, such as a WordPress
  # commenter's name. Without it a reader sees "&amp;".
  #
  # Unlike KantanPress::PlainText, it keeps the tags, and it decodes named
  # entities such as "&hellip;", which CGI.unescapeHTML leaves.
  module DecodeEntities
    module_function

    # Every "<" goes in escaped, so the parser reads no tag and only decodes
    # entities. A bare "&" stays as it is.
    def call(text) = Nokogiri::HTML5.fragment(text.to_s.gsub("<", "&lt;")).text
  end
end
