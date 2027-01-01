# frozen_string_literal: true

require "yaml"

module Sketch
  # What a diagram says, as its author wrote it: boxes in rows from top to bottom, and the arrows between them.
  class Description
    # What a box means, and so its colour. :step is the ordinary one, without a colour. :note is a remark, without a box.
    KINDS = %i[start step ask leave owner good note].freeze
    ANSWERS = {"yes" => "no", "no" => "yes"}.freeze
    KNOWN = [*KINDS.map(&:to_s), *ANSWERS.keys, "id", "beside", "wide", "down"].freeze

    # column: 0, 1, or nil for the full width
    Box = Data.define(:id, :kind, :text, :row, :column)
    # way: nil for the shortest, :loop for around the outside on the left, or :slant for straight across to the next row
    Arrow = Data.define(:from, :to, :label, :way)

    attr_reader :name, :title, :subtitle, :boxes, :arrows, :columns, :lanes

    def initialize(name, text)
      @name = name
      told = YAML.safe_load(text)
      @title, @subtitle = told.fetch("title"), told.fetch("subtitle")
      @columns, @lanes, @words = told["columns"] || [214, 184], told["lanes"], told["words"]
      @boxes, @arrows = [], []
      read(told.fetch("flow"))
      Array(told["arrows"]).each { connect(it["from"], it["to"], it["label"], it["way"]&.to_sym) }
    rescue KeyError, Psych::SyntaxError => e
      raise Mistake, "#{name}: #{e.message}"
    end

    # The same story as sentences, for everybody who cannot or does not want to see it. Most diagrams write their own; for a
    # plain flowchart it follows from the boxes, and can never say something else than the picture.
    def words = @words || @sentences

    private

    def read(flow)
      @sentences, above = [], nil
      flow.each_with_index do |item, row|
        main = place(item, row, item["wide"] ? nil : 0)
        side = aside(item, row, main)
        connect(above.first.id, main.id, above.last) if main && above
        above = nil
        next unless main
        say(item, main, side)
        above = [main, item.fetch("down") { side && ANSWERS[answer(item)] }] unless item["down"] == false
      end
    end

    # A comma in a short form such as { step: this, and that } makes a second name without a value, so names are checked.
    def place(item, row, column)
      unknown = item.keys - KNOWN
      raise Mistake, "#{name}: nobody knows '#{unknown.first}'. A text with a comma or a colon needs quotes" if unknown.any?
      kind = KINDS.find { item.key?(it.to_s) } or return
      Box.new(id: item["id"] || "#{row}-#{column}", kind:, text: item[kind.to_s].to_s, row:, column:).tap { @boxes << it }
    end

    def answer(item) = ANSWERS.keys.find { item.key?(it) }

    # The box on the right: the other answer to a question, or something that stands beside a step.
    def aside(item, row, main)
      place(item["beside"], row, 1) if item["beside"]
      given = answer(item) or return
      place(item[given], row, 1).tap { connect(main.id, it.id, given) }
    end

    def connect(from, to, label, way = nil)
      ends = [from, to].map { |id| @boxes.find { it.id == id.to_s } or raise Mistake, "#{name}: there is no box #{id}" }
      @arrows << Arrow.new(*ends, label, way)
    end

    def say(item, main, side)
      return @sentences << "#{main.text}." unless side
      given = answer(item)
      @sentences << "#{main.text} If #{given}: #{side.text}. If #{ANSWERS[given]}, it goes on."
    end
  end
end
