# frozen_string_literal: true

require "yaml"

module Belay
  class Settings
    # The text of belay.yml as plain values: hashes with text keys, lists, texts, numbers, true, false and nil.
    #
    # It walks the syntax tree and never asks YAML for objects, because Ruby's YAML.safe_load
    # - turns an unquoted 10:30 into 37800, 2.10 into 2.1, 012 into 10 and the name "on" into true;
    # - lets "<<" overwrite the settings written next to it when it comes after them;
    # - forgets, without a word, the first of two services with the same name.
    # And what cannot build objects cannot be tricked into building one.
    class Document
      def initialize(text, where:, problems:)
        @text, @where, @problems, @anchors = text, where, problems, {}
      end

      # => Hash. Small mistakes go to the list of problems; a text that is no YAML at all raises Fail.
      def to_h
        raise Fail, "#{@where} is not a text in UTF-8" unless @text.valid_encoding?
        documents = YAML.parse_stream(@text).children
        raise Fail, "#{@where} holds several documents; take the lines with --- away" if documents.size > 1
        values = documents.first && value(documents.first.root)
        raise Fail, "#{@where} is empty; start with a copy of belay.example.yml" if values.nil?
        raise Fail, "#{@where} must hold settings such as box: homeserver" unless values.is_a?(Hash)
        values
      rescue Psych::SyntaxError => e
        raise Fail, "#{@where} is not valid YAML at line #{e.line}: #{[e.problem, e.context].compact.join(" ")}. " \
          "Look for a missing quote or bracket, or for lines that do not line up, there or just above"
      end

      private

      def value(node)
        return @anchors.fetch(node.anchor) { problem(node, "*#{node.anchor} points to nothing above it") } if node.alias?
        problem(node, "take #{node.tag} away; Belay reads plain values only") if node.tag
        found = case node
        when Psych::Nodes::Mapping then mapping(node)
        when Psych::Nodes::Sequence then node.children.map { value(it) }
        else scalar(node)
        end
        # Only now: something that contains itself is a mistake.
        @anchors[node.anchor] = found if node.anchor
        found
      end

      def mapping(node)
        own, inherited, lines = {}, {}, {}
        node.children.each_slice(2) do |key, content|
          next problem(key, "a name must be a simple word") unless key.scalar?
          if lines.key?(key.value)
            next problem(key, "'#{key.value}' is already on line #{lines[key.value]}; keep one of them")
          end
          lines[key.value] = key.start_line + 1
          found = value(content)
          (key.value == "<<") ? inherited = merged(content, found) : own[key.value] = found
        end
        inherited.merge(own)
      end

      def merged(node, found)
        parts = found.is_a?(Array) ? found : [found]
        return parts.reverse.reduce({}, :merge) if parts.all?(Hash)
        problem(node, "<< takes over the settings of another block, such as <<: *proxy")
        {}
      end

      # Only what can be written back in the same way becomes a number. So nothing is ever lost.
      def scalar(node)
        text = node.value
        return text if node.quoted
        case text
        when "", "~", "null" then nil
        when "true" then true
        when "false" then false
        when /\A-?\d+\z/ then (text.to_i.to_s == text) ? text.to_i : text
        when /\A-?\d+\.\d+\z/ then (text.to_f.to_s == text) ? text.to_f : text
        else text
        end
      end

      def problem(node, sentence)
        @problems << "line #{node.start_line + 1}: #{sentence}"
        nil
      end
    end
  end
end
