# frozen_string_literal: true

module Fakes
  # The power fails. No rescue may catch this.
  PowerCut = Class.new(Exception) # standard:disable Lint/InheritException

  # A clock that runs only when somebody sleeps.
  class Clock
    attr_reader :now

    def initialize(now = Time.new(2027, 1, 10, 12, 0)) = @now = now

    def sleep(seconds) = @now += seconds

    def ticks = @now.to_f
  end

  # A service with one version, one container and its data, in memory. Starting a version on the data leaves a trace there, as
  # a migration does, so a test can see on which data which version ever ran.
  class Stack
    Service = Struct.new(:id, :ready_seconds, :stable_seconds, :counts, :updates)

    attr_accessor :pinned, :container, :data, :policy, :power
    attr_reader :service, :orders

    # sick: {version => what is wrong with it} · power: fails before the order with this number
    def initialize(version: "1.0", data: ["rows:3"], sick: {}, power: nil)
      @pinned, @data, @sick, @power = version, data, sick, power
      @container = {version:, running: true}
      @policy, @orders = "always", []
      @service = Service.new("wiki", 30, 10, [], ["app"])
    end

    def story = {"blocks" => {"app" => @pinned}, "service" => "wiki"}

    def stop
      order(:policy) { @policy = "no" }
      order(:stop) { @container[:running] = false }
    end

    def up
      order(:create) { @container = {version: @pinned, running: false} unless @container[:version] == @pinned }
      order(:start) { run }
      order(:policy) { @policy = "always" }
    end

    def pin(pins) = order(:pin) { @pinned = pins["app"].is_a?(String) ? pins["app"] : pins["app"].image.tag }
    def put(blocks) = order(:put) { @pinned = blocks["app"] }

    def save_data(folder)
      raise Belay::Fail, "the disk is full" if @sick[:backup]
      order(:save) { File.write(File.join(folder, "archive"), Marshal.dump(@data)) }
      order(:saved) { [{"place" => "data"}] }
    end

    def restore_data(folder, _saved)
      raise Belay::Fail, "the archive cannot be read" if @sick[:restore]
      order(:erase) { @data = ["half"] }
      order(:restore) { @data = Marshal.load(File.binread(File.join(folder, "archive"))) }
    end

    def holds?(_saved) = false
    def reachable? = true
    def give_back_policies = @policy = "always"

    def spoil = order(:spoil) { @data = ["spoiled"] }
    def run_once(_service, command) = order(:command) { @data += ["ran #{command.join(" ")}"] }
    def logs = "the last words"
    def counts = []

    def observe(since:) = self

    def look
      raise Belay::Fail, "it is not running" unless @container[:running]
      raise Belay::Final, @sick[@container[:version]] if @sick[@container[:version]]
      @container
    end

    # The server starts again. Docker starts whatever has a restart policy, before Belay can do anything.
    def boot
      @power = nil
      @container[:running] = false
      run if @policy == "always"
    end

    private

    def run
      @container[:running] = true
      @data += ["seen by #{@container[:version]}"] unless @data.include?("seen by #{@container[:version]}")
    end

    def order(name)
      @orders << name
      raise PowerCut if @power == @orders.size
      yield
    end
  end
end
