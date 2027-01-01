# frozen_string_literal: true

require "tmpdir"
require_relative "stack"
require_relative "workshop"

module Fakes
  # A service in memory that whole jobs can work on: Fakes::Stack, with images, numbers and a setup.
  class Resident < Stack
    attr_accessor :profile, :digests, :tally, :on_verify

    # digests: {version => the digest of its image} · tally: -> { [numbers] }
    def initialize(profile:, digests:, **more)
      super(**more)
      @profile, @digests, @tally = profile, digests, -> { [] }
    end

    def service = @profile
    def story = {"blocks" => {"app" => @pinned}, "service" => {"id" => @profile.id}}
    def counts = @tally.call
    def setup = "setup"
    def size = 1
    def variable_names = {"app" => []}
    def places = ["/srv/wiki/data"]
    def pins = {"app" => Belay::Domain::Pin.new(image: "wiki:x@#{@digests.fetch(@container[:version])}")}
    def running = pins.transform_values { Belay::Domain::Running.new(image: it.image, created_at: nil, labels: {}, environment: {}) }

    def verify(pins)
      @on_verify&.call(pins)
      {"the model" => "that Compose makes of it"}
    end

    def pin(pins) = order(:pin) { @pinned = @digests.key(pins["app"].image.digest) }
  end

  # A workshop in which whole jobs can work. The copy is a resident of its own.
  class Town < Workshop
    attr_accessor :copy_sick, :on_rehearse

    def rehearse(live, log:)
      @on_rehearse&.call
      Dir.mktmpdir do |root|
        copy = Resident.new(profile: live.service, digests: live.digests, version: live.container[:version], sick: @copy_sick || {})
        copy.define_singleton_method(:root) { root }
        yield copy
      end
    end

    def fetch(_image) = true
    def keep(_image, as:) = true
  end
end
