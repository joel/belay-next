# frozen_string_literal: true

# Whatever a plugin says, the engine must end up with an answer or a Fail, and never with an error that nobody expects.
RSpec.describe "Nonsense from a plugin" do
  random = Random.new(42)
  pieces = [nil, true, 0, -1, 1e300, 10**40, "", "a", "1.0", "v1", "\u0000", "\xFF", "\\ud800", "\\udc00", "\\ud800x", "\u202E", "https://api.example.org/", "https://[::1", "http://a b/", "service:/", "service:", "GET", "ok",
    "2027-01-01", "2027-99-99T00:00:00Z", [], {}, [[]], "x" * 3000].freeze
  keys = %w[fetch answer error url method headers body versions version published notes state why numbers message retry Host \\ud800 \\udc00]

  define_method(:nonsense) do |depth = 0|
    case random.rand((depth > 3) ? 1 : 4)
    when 0 then pieces.sample(random:)
    when 1 then Array.new(random.rand(3)) { nonsense(depth + 1) }
    else Array.new(random.rand(1..4)) { [keys.sample(random:), nonsense(depth + 1)] }.to_h
    end
  end

  # As a program would write it: also with half of a letter, or a lone surrogate, which valid JSON can hold.
  def line(value)
    case value
    when Hash then "{#{value.map { |key, inside| "\"#{key}\":#{line(inside)}" }.join(",")}}"
    when Array then "[#{value.map { line(it) }.join(",")}]"
    when String then "\"#{value.gsub("\u0000", "\\\\u0000") { it }}\"".b.force_encoding("UTF-8")
    else value.to_json
    end
  rescue ArgumentError
    "\"#{value}\""
  end

  it "ends in a sentence" do
    contract = Belay::Plugins::Contract
    wire = web("GET https://api.example.org/" => page("hi"))
    gate = Belay::Plugins::Gate.new(name: "tester", origins: Belay::Plugins::Gate.origins(["api.example.org"], {}, []), wire:, door: ->(_) { page("hi") })
    ends = Hash.new(0)
    3000.times do
      said = line({%w[fetch answer error].sample(random:) => nonsense(1)})
      contract::QUESTIONS.each do |ask|
        case contract.message(said)
        in ["fetch", inside] then JSON.generate(gate.fetch(contract.request(inside), seconds: 1))
        in ["answer", inside] then contract.answer(ask, inside)
        in ["error", inside] then contract.error(inside)
        end
        ends[:understood] += 1
      rescue Belay::Fail => e
        expect(e.message).to be_valid_encoding
        ends[:refused] += 1
      end
    end
    expect(ends.values_at(:understood, :refused)).to all(be > 100)
  end
end
