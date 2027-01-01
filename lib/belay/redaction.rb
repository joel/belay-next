# frozen_string_literal: true

module Belay
  # Hides secrets in text that leaves the engine: logs, messages, errors, and everything the reader gets. Such text quotes
  # settings more often than one would think. It is a net below, not the promise itself: nobody hands secrets to it on
  # purpose. When in doubt it hides too much.
  module Redaction
    HIDDEN = "[hidden]"

    WORDS = /password|passwd|passphrase|requirepass|masterauth|(?<![a-z])pass(?![a-z])|(?-i:[a-z]Pass(?![a-z]))|pwd|secret|token|credential|
      (?:api|private|encryption|access|signing|master)[-_.]?key|[-_]key(?![a-z])/xi
    # No name is longer than this. Without a limit, a long line without spaces would take for ever.
    NAME = /(?<![\w.-])(?=[\w.-]{0,80}?(?:#{WORDS}))[\w.-]{1,120}/

    SHAPES = [
      /-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(?:-----END [A-Z ]*PRIVATE KEY-----|\z)/m,
      /\b\d{8,12}:[A-Za-z0-9_-]{30,}/, # Telegram
      /\beyJ[\w-]{10,}\.[\w-]+\.[\w-]*/, # a signed web token
      /\b(?:sk|tk|ghp|gho|ghu|ghs|ghr|github_pat|xox[a-z]|glpat|dckr_pat)[-_][A-Za-z0-9_-]{12,}/,
      /\bAKIA[A-Z0-9]{16}\b/
    ].freeze

    LOGIN = %r{(://[^\s/:@"']*):[^\s"']*@} # scheme://user:password@host, also without a user. People do write / in a password
    TOKEN_AS_LOGIN = %r{://[^\s/:@"']{16,}@}
    HEADER = /\b((?:proxy-)?authorization["']?\s*[:=]\s*["']?(?:(?:basic|bearer|token|digest)\s+)?)[^\s"']+/i
    BEARER = /\b(bearer\s+)[\w.~+\/=-]{8,}/i
    QUOTED_PAIR = /(["'])(#{NAME}=)(?:(?!\1)[^\n])*/ # "NAME=value with spaces"
    PAIR = /(#{NAME}["']?\s*(?:=>|[:=])\s*)("(?:\\.|[^"\\\n])*"?|'[^'\n]*'?|[^\s"']+)/
    FLAG = /((?=-)#{NAME}["']?[\s,]+["']?)[^\s"',]+/ # --requirepass value, and "--requirepass", "value"

    module_function

    def hide(text)
      text = SHAPES.reduce(text.to_s.dup.force_encoding(Encoding::UTF_8).scrub) { |left, shape| left.gsub(shape, HIDDEN) }
      text.gsub(LOGIN) { "#{$1}:#{HIDDEN}@" }
        .gsub(TOKEN_AS_LOGIN) { "://#{HIDDEN}@" }
        .gsub(HEADER) { "#{$1}#{HIDDEN}" }
        .gsub(BEARER) { "#{$1}#{HIDDEN}" }
        .gsub(QUOTED_PAIR) { "#{$1}#{$2}#{HIDDEN}" }
        .gsub(PAIR) { "#{$1}#{quote($2)}#{HIDDEN}#{quote($2)}" }
        .gsub(FLAG) { "#{$1}#{HIDDEN}" }
    end

    # True when a variable with this name probably holds a secret.
    def secret_name?(name) = WORDS.match?(name.to_s)

    def quote(value) = value[/\A["']/]
  end
end
