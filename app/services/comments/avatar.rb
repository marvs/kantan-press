require "zlib"

module Comments
  # The initials and the colour for a commenter's avatar. A comment has a name
  # and nothing else (no email, so no Gravatar), so the avatar is made from the
  # name.
  #
  # The hue comes from a checksum of the name, so the same name always gets the
  # same colour, on every page and after every deploy. The theme turns it into a
  # colour, for example hsl(var(--hue) 45% 88%).
  class Avatar
    Result = Data.define(:initials, :hue)

    # A word is a run of letters and digits. Symbols such as @ are skipped, so
    # "@marvs" is M, not @.
    WORD = /[\p{L}\p{N}][\p{L}\p{M}\p{N}]*/

    def self.call(name) = new(name).call

    def initialize(name)
      @name = name.to_s.strip
    end

    def call
      Result.new(initials: initials, hue: Zlib.crc32(key) % 360)
    end

    private
      # A blank name shows as "Anonymous", so its avatar is A.
      def initials
        return "A" if @name.empty?

        words = @name.scan(WORD)
        return "?" if words.empty?

        [ words.first, (words.last if words.size > 1) ].compact.map { |word| first_letter(word) }.join.upcase
      end

      # A whole grapheme, so a decomposed é keeps its accent.
      def first_letter(word) = word[/\X/]

      def key = @name.empty? ? "anonymous" : @name.downcase.squish
  end
end
