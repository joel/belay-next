# frozen_string_literal: true

require "time"

# What docs/internals/api.md promises, as a test. It only reads, so it can run against anything that answers
# call(action, **arguments), a real engine too:
#
#   it_behaves_like("the API") { let(:api) { ... } }
#
# The more there is to see behind the API (services in every state, runs, plugins), the more this checks.
module APIShape
  TEXT = ->(value) { value.is_a?(String) && !value.empty? }
  # Text that somebody else wrote. It may be empty, because "no notes" is an answer too.
  WRITING = ->(value) { value.is_a?(String) }
  NUMBER = ->(value) { value.is_a?(Numeric) }
  COUNT = ->(value) { value.is_a?(Integer) && value >= 0 }
  FLAG = ->(value) { value == true || value == false }
  TIME = ->(value) { value.is_a?(String) && value.match?(/(?:[+-]\d\d:\d\d|Z)\z/) && Time.iso8601(value) }
  DAY = ->(value) { value.is_a?(String) && value.match?(/\A\d{4}-\d\d-\d\d\z/) }
  CLOCK = ->(value) { value.is_a?(String) && value.match?(/\A\d\d?:\d\d\z/) }
  ANYTHING = ->(value) { value.is_a?(Hash) }

  Maybe = Data.define(:shape)
  List = Data.define(:shape)
  One = Data.define(:choices)

  def self.maybe(shape) = Maybe.new(shape)
  def self.list(shape) = List.new(shape)
  def self.one(*values) = One.new(values)

  STAGE = one("read", "download", "copy", "backup", "update", "check", "back", "drill")
  KIND = one("update", "adopt", "drill", "go_back", "review")
  RUN_STATUS = one("queued", "running", "ok", "refused", "failed", "halted")
  OPINION = {decision: TEXT, summary: WRITING, changes: list(TEXT), steps: list(TEXT), read_at: TIME}.freeze

  RUN = {
    id: COUNT, service: TEXT, title: TEXT, kind: KIND, status: RUN_STATUS, asked_by: TEXT,
    from: maybe(TEXT), to: maybe(TEXT), rebuild: FLAG,
    created_at: TIME, started_at: maybe(TIME), finished_at: maybe(TIME), error: maybe(TEXT),
    stage: maybe(STAGE), touched_live: FLAG, caught: FLAG,
    stages: list({id: STAGE, started_at: TIME, finished_at: maybe(TIME), note: maybe(TEXT)}),
    opinion: maybe(OPINION), steps: list(TEXT)
  }.freeze

  NEXT = {
    release: TEXT, version: TEXT, rebuild: FLAG, major: FLAG, url: maybe(TEXT), published_at: maybe(TIME),
    ready_at: TIME, hurried: FLAG, slot: maybe(TIME), because: maybe(TEXT), newest: TEXT, later: list(TEXT),
    blocked: maybe(one("watch", "new", "paused", "held", "asks", "unread", "review", "manual")),
    approval: TEXT, opinion: maybe(OPINION)
  }.freeze

  SERVICE = {
    id: TEXT, title: TEXT, about: maybe(TEXT), group: maybe(TEXT), link: maybe(TEXT),
    mode: one("auto", "manual", "watch"), why: maybe(TEXT),
    version: maybe(TEXT), since: maybe(TIME), checked_at: maybe(TIME), error: maybe(TEXT),
    status: one("halted", "running", "unknown", "new", "current", "watched", "held", "waiting", "paused", "planned"),
    paused: FLAG, adopted_at: maybe(TIME), setup_changed: FLAG, skips: ANYTHING,
    busy: maybe({run: COUNT, kind: KIND, status: RUN_STATUS, stage: maybe(STAGE)}),
    next: maybe(NEXT), concerns: {security: COUNT, ends: maybe(DAY), closes: COUNT}, last: maybe(RUN),
    can: list(one("adopt", "drill", "update", "skip", "unskip", "pause", "resume", "go_back"))
  }.freeze

  DETAIL = SERVICE.merge(
    notes: list({version: TEXT, published_at: maybe(TIME), url: maybe(TEXT), text: WRITING, breaking: maybe(WRITING), major: FLAG}),
    back: maybe({run: COUNT, version: TEXT, from: TEXT, at: TIME, data: FLAG, files_changed: FLAG}),
    safety: {
      data: list(TEXT), check: maybe(TEXT), counts: list(TEXT), with: list(TEXT), updates: list(TEXT), plugins: list(TEXT),
      wait_days: NUMBER, hurries: FLAG, backups: COUNT, keep: COUNT, drilled_at: maybe(TIME)
    },
    warnings: list({
      id: TEXT, kind: one("security", "end_of_life"), severity: maybe(one("low", "medium", "high", "critical")), title: TEXT, url: maybe(TEXT), published_at: maybe(TIME),
      package: maybe(TEXT), fixed: list(TEXT), on: maybe(DAY), plugin: TEXT, sure: FLAG, closed: FLAG
    }),
    steps: list(TEXT), history: list(RUN)
  ).freeze

  OVERVIEW = {
    box: TEXT, belay: TEXT, now: TIME, pulse: COUNT, checked_at: maybe(TIME), checking: FLAG, paused: FLAG, quiet: FLAG,
    halted: maybe({service: TEXT, title: TEXT, run: COUNT, at: TIME, why: TEXT, folder: maybe(TEXT)}),
    schedule: {at: CLOCK, days: list(one(*0..6)), quiet: list(list(CLOCK))}, reader: FLAG,
    running: maybe(RUN), queue: list(RUN), services: list(SERVICE), history: list(RUN)
  }.freeze

  ANSWER = one("versions", "running", "check", "event", "warnings")
  STOPPED = {level: one("withdrawn", "harmful"), why: TEXT, link: maybe(TEXT)}.freeze
  INSTALLED = {
    name: TEXT, title: TEXT, about: maybe(TEXT), version: TEXT, homepage: maybe(TEXT),
    answers: list(ANSWER), events: list(TEXT), hosts: list(TEXT), secrets: list(TEXT), registry: TEXT,
    newer: maybe({version: TEXT, more: list(TEXT)}), stopped: maybe(STOPPED), kept_out: maybe(TEXT),
    used_by: list(TEXT), resting: maybe(TIME), last_error: maybe(TEXT), last_used_at: maybe(TIME)
  }.freeze

  REVIEW = one("ours", "read", "checked")
  OFFER = {
    registry: TEXT, name: TEXT, title: TEXT, about: maybe(TEXT), answers: list(ANSWER), hosts: list(TEXT), publisher: maybe({name: TEXT, url: maybe(TEXT)}), review: REVIEW,
    version: TEXT, icon: maybe(TEXT), stopped: maybe(STOPPED), problem: maybe(TEXT), installed: maybe(TEXT)
  }.freeze
  MARKET = {
    registries: list({name: TEXT, listed_as: maybe(TEXT), title: TEXT, private: FLAG, fetched_at: maybe(TIME), stale: FLAG, error: maybe(TEXT), page: FLAG}), plugins: list(OFFER), looking: FLAG
  }.freeze
  PLUGIN = OFFER.merge(
    homepage: maybe(TEXT), licence: maybe(TEXT), source: maybe(TEXT), readme: maybe(WRITING), digest: TEXT, events: list(TEXT), secrets: list(TEXT),
    told: list(TEXT), more: list(TEXT), lines: maybe(TEXT), written: FLAG, versions: list({version: TEXT, added: maybe(TIME), review: REVIEW, stopped: maybe(STOPPED)}),
    can: maybe(one("add", "update")), why: maybe(TEXT), command: maybe(TEXT)
  ).freeze

  MESSENGER = {name: TEXT, last_error: maybe(TEXT), last_sent_at: maybe(TIME)}.freeze

  EVENT = {seq: COUNT, id: TEXT, type: one(*Belay::Domain::Event::TYPES.keys), subject: maybe(TEXT), at: TIME, data: ANYTHING}.freeze

  # Every place where a value is not what the contract says, as "services[2].next.slot is 12".
  def self.faults(value, shape, at = "the answer")
    case shape
    in Maybe then value.nil? ? [] : faults(value, shape.shape, at)
    in List
      return ["#{at} is #{value.inspect}, not a list"] unless value.is_a?(Array)
      value.each_with_index.flat_map { |item, i| faults(item, shape.shape, "#{at}[#{i}]") }
    in One then shape.choices.include?(value) ? [] : ["#{at} is #{value.inspect}, not one of #{shape.choices.join(", ")}"]
    in Hash
      return ["#{at} is #{value.inspect}, not an object"] unless value.is_a?(Hash)
      shape.flat_map { |key, inner| value.key?(key) ? faults(value[key], inner, "#{at}.#{key}") : ["#{at}.#{key} is missing"] }
    in Proc then fits?(shape, value) ? [] : ["#{at} is #{value.inspect}"]
    end
  end

  def self.fits?(check, value)
    check.call(value)
  rescue ArgumentError
    false
  end
end

RSpec::Matchers.define :have_shape do |shape|
  match { |answer| (@faults = APIShape.faults(answer, shape)).empty? }
  failure_message { "the answer differs from docs/internals/api.md:\n  #{@faults.first(12).join("\n  ")}" }
end

RSpec.shared_examples "the API" do
  let(:overview) { api.call(:overview) }
  let(:services) { overview[:services] }

  it "gives the overview its shape" do
    expect(overview).to have_shape(APIShape::OVERVIEW)
  end

  it "gives every service its shape, and the same facts as in the overview" do
    services.each do |service|
      detail = api.call(:service, service: service[:id])
      expect(detail).to have_shape(APIShape::DETAIL)
      expect(detail.slice(:id, :title, :version, :mode)).to eq service.slice(:id, :title, :version, :mode)
    end
  end

  it "answers every run that it names, with numbered lines" do
    runs = [overview[:running], *overview[:queue], *overview[:history]].compact
    runs.each do |run|
      answer = api.call(:run, run: run[:id], after: 0)
      expect(answer).to have_shape(APIShape::RUN.merge(lines: APIShape.list(->(line) { line in [Integer, String, String] })))
      expect(%w[copy drill] - run[:stages].map { it[:id] }).not_to be_empty, "a page cannot draw both"
      numbers = answer[:lines].map(&:first)
      expect(numbers).to eq numbers.sort.uniq
      next if numbers.empty?
      expect(api.call(:run, run: run[:id], after: numbers.first)[:lines].map(&:first)).to all(be > numbers.first)
    end
  end

  it "tells about plugins and events" do
    expect(api.call(:plugins)).to have_shape({
      installed: APIShape.list(APIShape::INSTALLED), messengers: APIShape.list(APIShape::MESSENGER)
    })
    events = api.call(:events, after: 0)
    expect(events).to have_shape({events: APIShape.list(APIShape::EVENT)})
    expect(events[:events].map { it[:seq] }).to eq events[:events].map { it[:seq] }.sort
  end

  it "tells what the registries offer, and for each plugin what can be done with it" do
    market = api.call(:market)
    expect(market).to have_shape(APIShape::MARKET)
    market[:plugins].each do |offer|
      plugin = api.call(:plugin, registry: offer[:registry], name: offer[:name])
      expect(plugin).to have_shape(APIShape::PLUGIN)
      expect(plugin.slice(*offer.keys)).to eq offer
      expect(plugin[:can].nil?).to eq(!plugin[:why].nil?), "#{offer[:name]}: a page needs a button or a reason"
    end
  end

  it "gives the pulse alone, for pages that ask often" do
    expect(api.call(:pulse)).to have_shape({pulse: APIShape::COUNT})
  end

  it "uses only symbols as keys, as after a journey through JSON" do
    strings = ->(value) do
      case value
      when Hash then value.keys.grep_v(Symbol) + value.values.flat_map(&strings)
      when Array then value.flat_map(&strings)
      else []
      end
    end
    expect(strings.call(overview)).to be_empty
  end

  it "says what comes next exactly where the status speaks of it" do
    services.each do |service|
      expect(service[:next]).not_to be_nil, "#{service[:id]} is #{service[:status]} without a next release" if %w[watched held waiting planned].include?(service[:status])
      expect(service[:next]).to be_nil, "#{service[:id]} is current, but has a next release" if service[:status] == "current"
      expect(service[:next][:slot]).not_to be_nil if service[:status] == "planned"
      expect(service[:version]).to be_nil if service[:status] == "unknown"
    end
  end

  it "offers only what the service is ready for" do
    services.each do |service|
      detail = api.call(:service, service: service[:id])
      expect(detail[:can]).to eq(detail[:can].uniq)
      expect(detail[:can]).not_to include("update"), "#{detail[:id]} is not adopted" if detail[:adopted_at].nil?
      expect(detail[:next]).not_to be_nil, "#{detail[:id]}: no release to offer" if (detail[:can] & %w[update skip]).any?
      expect(detail[:back]).not_to be_nil, "#{detail[:id]}: nothing to go back to" if detail[:can].include?("go_back")
    end
  end

  it "counts the same warnings as it lists" do
    services.each do |service|
      known = api.call(:service, service: service[:id])[:warnings].select { it[:sure] && it[:kind] == "security" }
      expect(service[:concerns]).to include(security: known.size, closes: known.count { it[:closed] }), service[:id]
    end
  end

  it "calls a service new again when its set-up changed" do
    services.select { it[:setup_changed] && !%w[halted running unknown].include?(it[:status]) }.each do |service|
      expect(service[:status]).to eq("new"), "#{service[:id]} is #{service[:status]} although its set-up changed"
      expect(service[:can]).not_to include("update")
    end
  end
end
