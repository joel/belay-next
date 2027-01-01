# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe Belay::Web::Words do
  subject(:words) { described_class.new("2027-01-10T12:00:00+01:00") } # a Sunday

  it "names a day from where we stand" do
    {
      "2027-01-10T23:59:00+01:00" => "today", "2027-01-11T00:01:00+01:00" => "tomorrow", "2027-01-09T23:59:00+01:00" => "yesterday",
      "2027-01-14T10:30:00+01:00" => "Thursday", "2027-01-17T10:30:00+01:00" => "17 January", "2026-12-22T10:30:00+01:00" => "22 December",
      "2025-12-22T10:30:00+01:00" => "22 December 2025"
    }.each { |time, day| expect(words.day(time)).to eq day }
  end

  it "counts days in the zone of the server" do
    expect(described_class.new("2027-01-10T23:30:00+00:00").day("2027-01-11T00:40:00+01:00")).to eq "today"
  end

  it "says how long ago something was" do
    {"11:59:30" => "just now", "11:59:00" => "1 minute ago", "11:48:00" => "12 minutes ago", "09:00:00" => "3 hours ago"}.each do |time, text|
      expect(words.ago("2027-01-10T#{time}+01:00")).to eq text
    end
    expect(words.ago("2027-01-09T10:00:00+01:00")).to eq "yesterday at 10:00"
  end

  it "says how long something took" do
    {0 => "1 s", 72 => "72 s", 120 => "2 min", 5400 => "1 h 30 min"}.each do |seconds, text|
      from = Time.iso8601("2027-01-10T10:00:00+01:00")
      expect(words.lasted(from.iso8601, (from + seconds).iso8601)).to eq text
    end
  end

  it "folds words for searching" do
    expect(described_class.fold("Übersicht für André")).to eq "ubersicht fur andre"
  end

  it "makes sentences" do
    expect(described_class.sentence("the disk is full")).to eq "The disk is full."
    expect(described_class.sentence("Really?")).to eq "Really?"
    expect(described_class.sentence("plugins.example.org did not answer")).to eq "plugins.example.org did not answer."
    expect(described_class.list(%w[a b c])).to eq "a, b and c"
    expect(described_class.many(1, "update is", "updates are")).to eq "One update is"
    expect(described_class.many(12, "update is", "updates are")).to eq "12 updates are"
  end
end
