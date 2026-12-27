module KantanPress
  # Turns stored post markup into readable plain text, for excerpts, meta
  # descriptions and word counts.
  module PlainText
    # The tags that end a line on the page. Gutenberg writes list items and table
    # cells with no space between them, so without one "<li>Stoicism</li><li>Fire"
    # reads "StoicismFire". Any other tag can stand inside a word.
    LINE_BREAKS = %r{<(?:br|hr|/(?:p|div|h[1-6]|li|[uo]l|blockquote|pre|figure|figcaption|t[dhr]|d[td]))\b}i

    module_function

    def call(html)
      # Block delimiters are HTML comments, so they have to go before tags do or
      # their contents leak into the text.
      spaced = html.to_s.gsub(/<!--.*?-->/m, " ").gsub(LINE_BREAKS) { " #{it}" }
      stripped = ActionController::Base.helpers.strip_tags(spaced)

      # strip_tags leaves HTML entities encoded, and imported WordPress content
      # is full of them. Without decoding here the entity is escaped a second
      # time on output and the reader sees "All&#39;s" instead of "All's".
      CGI.unescapeHTML(stripped.to_s).squish
    end
  end
end
