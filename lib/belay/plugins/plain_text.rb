# frozen_string_literal: true

module Belay
  module Plugins
    # What a stranger wrote, made harmless for a terminal and a page: no colours, no moving of the cursor, no hidden
    # letters, no text that runs backwards, and never longer than expected.
    module PlainText
      SEQUENCES = %r{\e\[[0-?]*[ -/]*[@-~]|\e\][^\a\e]*(?:\a|\e\\)?|\e.?}
      # Control and format characters. Line breaks and tabs stay, and so does the joiner that many emoji are made with.
      HIDDEN = /[[:cntrl:]\p{Cf}&&[^\n\t\u200d]]/

      module_function

      # One line, for a sentence or a name.
      def line(text, max) = cut(clean(text).gsub(/\s+/, " ").strip, max)

      # With a capital at the start, unless it starts with a name such as plugin.yml or answer.versions.
      def sentence(text) = text.sub(/\A[a-z]+(?=[ ,])/, &:capitalize)

      # Several lines, for release notes and logs.
      def block(text, max) = cut(clean(text).strip, max)

      def clean(text)
        text.to_s.dup.force_encoding(Encoding::UTF_8).scrub.gsub(/\r\n?|[\u2028\u2029]/, "\n").gsub(SEQUENCES, "").gsub(HIDDEN, "")
      end

      def cut(text, max) = (text.length > max) ? "#{text[0, max - 1].rstrip}…" : text
    end
  end
end
