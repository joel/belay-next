# frozen_string_literal: true

require "json"
require "yaml"

module Belay
  module Docker
    # The text of a docker-compose.override.yml, where the pins live.
    #
    # Several services and the owner can write in this file. So Belay never loads and dumps it: that would lose comments, and
    # tags such as `!reset`, without a word. It looks up in the syntax tree which lines belong to a service, and replaces
    # only those. Every change gives a new Override.
    class Override
      MARK = "# Written by Belay"
      HEAD = <<~TEXT
        #{MARK}: the exact images that run here. Docker Compose reads this file by itself.
        # Belay changes only the blocks with the label belay.managed. You may add lines of your own.
      TEXT
      # Other updaters must leave a pinned service alone.
      LABELS = {
        "belay.managed" => "true",
        "com.centurylinklabs.watchtower.enable" => "false",
        "diun.enable" => "false"
      }.freeze

      # One key of a mapping, its value in the syntax tree, and the lines it covers.
      Entry = Data.define(:name, :node, :lines)

      attr_reader :text

      def initialize(text = "")
        @text = text
        @lines = text.lines
        @services = services
      rescue Psych::SyntaxError => e
        raise Refuse, "docker-compose.override.yml is not valid YAML (line #{e.line})"
      end

      def empty? = text.empty?

      # The services that Belay has pinned in this file.
      def managed = @services.keys.select { pin_of(it) }

      # The pin of a service, or nil when Belay did not pin it.
      def pin_of(service)
        parts = sections(service)
        return unless parts["image"] && values(parts["labels"])["belay.managed"] == "true"
        Domain::Pin.new(image: parts["image"].node.value, environment: values(parts["environment"]))
      end

      # In a block that the owner wrote, their own variables stay beside the new ones.
      def pin(service, pin)
        pin = pin.with(environment: values(sections(service)["environment"]).merge(pin.environment)) unless pin_of(service)
        changed = @services[service] ? change(service, pin) : add(service, block(service, pin))
        return changed if changed.pin_of(service) == pin && changed.others(service) == others(service)
        raise Refuse, "Belay cannot write its pin for #{service} into docker-compose.override.yml without changing something else"
      end

      # The lines of a service as they are, to put them back later with `put`. Nil when there are none.
      def block_of(service) = @services[service] && @lines[@services[service].lines].join

      def put(service, block)
        return remove(service) unless block
        @services[service] ? splice(@services[service].lines => block) : add(service, block)
      end

      protected

      # Everything except the three things that Belay writes for this service. It must be the same after every change.
      def others(service)
        rest = @root.except("services").transform_values { plain(it.node) }
        rest["services"] = @services.to_h do |name, entry|
          [name, (name == service) ? sections(name).except("image", "labels", "environment").transform_values { plain(it.node) } : plain(entry.node)]
        end
        rest["services"].delete(service) if rest["services"][service] == {}
        rest["services"].empty? ? rest.except("services") : rest
      end

      private

      def plain(node)
        case node
        when Psych::Nodes::Scalar then [node.tag, node.anchor, node.value]
        when Psych::Nodes::Alias then [:alias, node.anchor]
        else [node.class.name, node.tag, node.anchor, node.children.map { plain(it) }]
        end
      end

      def remove(service)
        return self unless @services[service]
        return splice(@services[service].lines => "") if @services.size > 1
        left = splice(@root["services"].lines => "")
        (left.text.lines.all? { it.start_with?("#") || it.strip.empty? } && text.start_with?(MARK)) ? self.class.new : left
      end

      def add(service, block)
        return self.class.new("#{HEAD}services:\n#{block}") if empty?
        return self.class.new("#{ended(text)}services:\n#{block}") unless @root.key?("services")
        last = @services.values.last
        return splice(@root["services"].lines => "services:\n#{block}") unless last
        after = last.lines.end
        splice((after...after) => ended_before(after) + block)
      end

      def change(service, pin)
        parts, inner = sections(service), inner(service)
        fresh = {
          "image" => image_line(pin, inner), "labels" => section("labels", parts["labels"], values(parts["labels"]).merge(LABELS), inner),
          "environment" => section("environment", parts["environment"], pin.environment, inner)
        }
        known, missing = fresh.partition { |name, _| parts[name] }
        edits = known.to_h { |name, lines| [parts[name].lines, lines] }
        after = @services[service].lines.end
        edits[after...after] = ended_before(after) + missing.map(&:last).join unless missing.empty?
        splice(edits)
      end

      def block(service, pin)
        inner = inner(service)
        "#{" " * indent}#{service}:\n#{image_line(pin, inner)}#{section("labels", nil, LABELS, inner)}#{section("environment", nil, pin.environment, inner)}"
      end

      def image_line(pin, inner) = "#{inner}image: #{pin.image.to_s.to_json}\n"

      # The labels or the variables of a service. A line whose value stays is kept as it is: a person may have written
      # ${VARIABLE} or a comment there.
      def section(name, entry, wanted, inner)
        return "" if wanted.empty?
        before, written = values(entry), rows(entry)
        first = written.values.first
        head = first ? @lines[entry.lines.begin...first.begin].join : "#{inner}#{name}:\n"
        margin = first ? @lines[first.begin][/\A */] : "#{inner}  "
        list = first && entry.node.is_a?(Psych::Nodes::Sequence)
        head + wanted.map { |key, value| (written[key] && before[key] == value) ? ended(@lines[written[key]].join) : margin + row(key, value, list) }.join
      end

      def row(key, value, list)
        return "#{key}: #{value.nil? ? "!reset null" : escape(value).to_json}\n" unless list
        raise Refuse, "docker-compose.override.yml has #{key} in a list, where nothing can be taken away. Write it as 'NAME: value' lines" if value.nil?
        "- #{"#{key}=#{escape(value)}".to_json}\n"
      end

      # {name => its lines} of a section that is written line by line, as a mapping or as a list.
      def rows(entry)
        node = entry&.node
        case node
        when Psych::Nodes::Mapping then (block_style?(node) && node.children.any?) ? entries(node, entry.lines.end).transform_values(&:lines) : {}
        when Psych::Nodes::Sequence
          return {} unless node.style == Psych::Nodes::Sequence::BLOCK
          node.children.each_with_index.to_h do |item, index|
            following = node.children[index + 1]&.start_line || entry.lines.end
            [item.value.split("=", 2).first, item.start_line...own_end(item.start_line, following)]
          end
        else {}
        end
      end

      # Compose reads $ as the start of a variable, and $$ as the character.
      def escape(value) = value.to_s.gsub("$") { "$$" }
      def unescape(value) = value.gsub("$$") { "$" }

      # Labels and variables can be written as a mapping or as a list of NAME=value.
      def values(entry)
        node = entry&.node
        return {} if node.nil?
        raise Refuse, "docker-compose.override.yml uses #{node.tag} where Belay has to write" if node.tag&.start_with?("!over", "!reset")
        inside = node.children || []
        unless inside.all?(Psych::Nodes::Scalar) && !node.is_a?(Psych::Nodes::Alias) && inside.none? { it.value == "<<" }
          raise Refuse, "docker-compose.override.yml uses an anchor where Belay has to write; write #{entry.name} out in full"
        end
        case node
        when Psych::Nodes::Mapping then inside.each_slice(2).to_h { |key, value| [key.value, scalar(value)] }
        when Psych::Nodes::Sequence then inside.to_h { |item| item.value.split("=", 2).then { |name, value| [name, value && unescape(value)] } }
        else {}
        end
      end

      def scalar(node)
        return if node.tag == "!reset" || (node.plain && !node.quoted && ["", "~", "null"].include?(node.value))
        unescape(node.value)
      end

      def services
        documents = YAML.parse_stream(@text).children
        raise Refuse, "docker-compose.override.yml holds more than one document" if documents.size > 1
        root = documents.first&.root
        raise Refuse, "docker-compose.override.yml is not a Compose file" unless root.nil? || root.is_a?(Psych::Nodes::Mapping)
        @root = root ? entries(root, @lines.size) : {}
        node = @root["services"]&.node
        return {} unless node.is_a?(Psych::Nodes::Mapping) && !node.children.empty?
        raise Refuse, "docker-compose.override.yml has its services on one line; write them as a block" unless block_style?(node)
        entries(node, @root["services"].lines.end)
      end

      def sections(service)
        node = @services[service]&.node
        return {} unless node.is_a?(Psych::Nodes::Mapping)
        raise Refuse, "docker-compose.override.yml has #{service} on one line; write it as a block" unless block_style?(node)
        entries(node, @services[service].lines.end)
      end

      def entries(mapping, stop)
        pairs = mapping.children.each_slice(2).to_a
        pairs.each_with_index.to_h do |(key, node), index|
          following = pairs[index + 1]&.first&.start_line || stop
          [key.value, Entry.new(name: key.value, node:, lines: key.start_line...own_end(key.start_line, following))]
        end
      end

      # Empty lines and comments before the next key belong to that key, not to the one above.
      def own_end(first, stop)
        stop -= 1 while stop > first + 1 && @lines[stop - 1].match?(/\A\s*(#.*)?$/)
        stop
      end

      def block_style?(node) = node.style == Psych::Nodes::Mapping::BLOCK

      def indent = @services.values.first ? @lines[@services.values.first.lines.begin][/\A */].size : 2

      # How far the lines of a service stand in. An owner who uses four spaces goes on with four.
      def inner(service)
        first = @services[service] && sections(service).values.first
        first ? @lines[first.lines.begin][/\A */] : " " * (indent * 2)
      end

      def ended(text) = (text.empty? || text.end_with?("\n")) ? text : "#{text}\n"

      # A line break, when the line before a new one has none because the file ends there.
      def ended_before(line) = (line.positive? && !@lines[line - 1].end_with?("\n")) ? "\n" : ""

      def splice(edits)
        lines = @lines.dup
        edits.sort_by { |range, _| -range.begin }.each { |range, replacement| lines[range] = replacement.empty? ? [] : [replacement] }
        self.class.new(lines.join)
      end
    end
  end
end
