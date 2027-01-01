# frozen_string_literal: true

require "did_you_mean"
require "shellwords"
require "uri"

module Belay
  class Settings
    # One block of belay.yml. It hands out values of the kind that is asked for. What does not fit is written down as a
    # problem, with its place, and the default is used, so that reading goes on and finds the other problems too.
    #
    # A message never repeats a value from a place where people put secrets.
    class Section
      NUMBER = /\A-?\d+(\.\d+)?\z/
      WHOLE = /\A-?\d+\z/
      YES_NO = {true => true, "yes" => true, "on" => true, false => false, "no" => false, "off" => false}.freeze

      attr_reader :values

      # place: how messages name this block, such as "" or "photos: check."
      def initialize(values, place, problems)
        @values, @place, @problems = values, place, problems
      end

      # => nil, so that a reader can return it in place of a value
      def problem(sentence)
        @problems << "#{@place}#{sentence}"
        nil
      end

      # True when something is in it. An empty text or list is as good as nothing, and must not pass for an answer.
      def given?(name) = ![nil, "", [], {}].include?(@values[name])

      def only(*known)
        (@values.keys - known).each { problem("#{it} is not a setting#{hint(it, known)}") }
        self
      end

      def text(name, default = nil)
        value = @values[name]
        return default if value.nil? || value == ""
        return value.to_s unless value.is_a?(Hash) || value.is_a?(Array)
        wrong(name, "must be a text", default)
      end

      # A text of a certain shape. The sentence says what to write.
      def shaped(name, shape, sentence, default = nil)
        value = text(name) or return default
        shape.match?(value) ? value : wrong(name, sentence, default)
      end

      def path(name, default = nil, like:)
        shaped(name, %r{\A/}, "must be a full path that starts with /, such as #{like}", default)
      end

      def url(name)
        value = text(name) or return
        return value if %w[http https].include?(URI(value).scheme) && !URI(value).host.to_s.empty?
        raise URI::InvalidURIError
      rescue URI::InvalidURIError
        wrong(name, "must be an address such as \"http://127.0.0.1:8080/\"")
      end

      def pattern(name)
        value = text(name) or return
        Regexp.new(value) && value
      rescue RegexpError => e
        wrong(name, "is not a valid pattern: #{e.message}")
      end

      def choice(name, default, *known)
        value = text(name) or return default
        return value.to_sym if known.include?(value)
        wrong(name, "must be #{known[..-2].join(", ")} or #{known.last}, not '#{value}'#{hint(value, known)}", default)
      end

      def number(name, default = nil, from:, to: nil, whole: false)
        value = @values[name]
        return default if value.nil?
        if (whole ? WHOLE : NUMBER).match?(value.to_s)
          found = whole ? value.to_i : value.to_f
          return found if (from..to).cover?(found)
        end
        range = to ? "from #{from} to #{to}" : "of #{from} or more"
        wrong(name, "must be a #{"whole " if whole}number #{range}", default)
      end

      def yes?(name, default)
        value = @values[name]
        return default if value.nil?
        YES_NO.fetch(value) { wrong(name, "must be true or false", default) }
      end

      # A list of texts.
      def list(name, default = [], like:)
        value = @values[name]
        return default if value.nil?
        unless value.is_a?(Array)
          like = [value.to_s] unless value.is_a?(Hash)
          return wrong(name, "must be a list; write #{name}: #{Flow.write(like)}", default)
        end
        return value.map(&:to_s) if value.none? { it.nil? || it == "" || it.is_a?(Hash) || it.is_a?(Array) }
        wrong(name, "must be a list of texts, such as #{name}: #{Flow.write(like)}", default)
      end

      # A program and its arguments. One text with spaces would be taken for the name of a program.
      def command(name, like:)
        value = @values[name]
        return list(name, like:) unless value.is_a?(String) && value != ""
        like = begin
          Shellwords.split(value)
        rescue ArgumentError # a quote without its partner
          like
        end
        wrong(name, "must be a list; write #{name}: #{Flow.write(like)}", [])
      end

      # The block under a name; an empty one when there is none.
      def section(name)
        value = @values[name]
        unless value.nil? || value.is_a?(Hash)
          problem("#{name} must hold settings by name, not a single value or a list")
          value = nil
        end
        Section.new(value || {}, "#{@place}#{name}.", @problems)
      end

      def without(names) = Section.new(@values.except(*names), @place, @problems)

      # A block for every name in this one.
      def sections = @values.keys.to_h { [it, section(it)] }

      # A list of blocks.
      def blocks(name)
        value = @values[name]
        return [] if value.nil?
        return wrong(name, "must be a list with a - before every entry", []) unless value.is_a?(Array) && value.all?(Hash)
        value.each_with_index.map { |entry, i| Section.new(entry, "#{@place}#{name}, entry #{i + 1}: ", @problems) }
      end

      # Where a secret is. What stands there instead is never repeated: it may be the secret itself.
      def secret(name, like:)
        value = @values[name]
        return Secret.new(file: value) if value.is_a?(String) && value.start_with?("/")
        unless value.is_a?(Hash)
          return problem("#{name} must be the path of a file that holds the secret, never the secret itself. Write #{name}: #{like}")
        end
        inside = section(name).only("file", "json")
        inside.problem("file is missing: name the JSON file that holds the secret") unless inside.given?("file")
        inside.problem("json is missing: list the keys that lead to the value, such as [bot, token]") unless inside.given?("json")
        Secret.new(file: inside.path("file", like: "/srv/other/settings.json"), json: inside.list("json", like: %w[bot token]))
      end

      # {plugin name => what it gets to know}; off: whether "off" may stand there instead, which gives nil
      def plugins(name, off: false)
        block = section(name)
        silent = off ? block.values.select { |_, value| YES_NO[value] == false } : {}
        block.without(silent.keys).named_plugins { |plugin, inside| inside.for_plugin(plugin) }.merge(silent.transform_values { nil })
      end

      # The same when this block itself has the names: {plugin name => what the caller makes of its block}
      def named_plugins
        sections.to_h do |plugin, inside|
          unless /\A[a-z0-9][a-z0-9-]*\z/.match?(plugin)
            problem("#{plugin} is not the name of a plugin; those have small letters, digits and dashes only")
          end
          [plugin, yield(plugin, inside)]
        end
      end

      # These values are passed on as they are. Only the plugin knows which settings it has.
      def for_plugin(plugin)
        @values.select { |name, value| Secret.in?(name, value) }.each_key do |name|
          instead = {plugin => {"secrets" => {name => "/etc/belay/secrets/#{plugin}-#{name}"}}}
          problem("#{name} looks like a secret, and those do not belong in belay.yml. Put it into a file of its own, and " \
            "write at the top level: plugins: #{Flow.write(instead)}")
        end
        @values
      end

      private

      def wrong(name, sentence, default = nil)
        problem("#{name} #{sentence}")
        default
      end

      def hint(word, known)
        close = DidYouMean::SpellChecker.new(dictionary: known).correct(word).first
        close ? ". Did you mean #{close}?" : ""
      end
    end
  end
end
