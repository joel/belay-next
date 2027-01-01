# frozen_string_literal: true

module Belay
  module Domain
    # Numbers that may never fall across an update: rows, users, files. Counted before, and compared after.
    Tally = Data.define(:counts, :numbers) do
      # counts: in the order of belay.yml · numbers: what plugin checks reported, {plugin => {name => number}}
      def initialize(counts: [], numbers: {}) = super

      def self.load(told) = told && new(counts: told["counts"] || [], numbers: told["numbers"] || {})

      def dump = {"counts" => counts, "numbers" => numbers}

      # A sentence about the first number that is smaller now, or nil. names: what the counts are called.
      def lost(now, names)
        index = counts.each_index.find { now.counts[it].to_i < counts[it] }
        return "#{names[index]} fell from #{counts[index]} to #{now.counts[index].to_i}: data is missing" if index
        numbers.each do |plugin, before|
          name, was = before.find { |key, value| now.numbers.dig(plugin, key) && now.numbers[plugin][key] < value }
          return "#{name} fell from #{was} to #{now.numbers[plugin][name]}, says the check #{plugin}" if name
        end
        nil
      end
    end
  end
end
