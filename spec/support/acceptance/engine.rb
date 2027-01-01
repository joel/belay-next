# frozen_string_literal: true

require "json"
require "socket"
require "time"
require_relative "shell"

module Acceptance
  # Belay as the owner has it: a settings file, a process, a socket and a command line. The driver knows how each generation
  # spells these; everything here speaks the language of docs/internals/api.md.
  class Engine
    ENDED = %w[ok refused failed halted].freeze

    attr_reader :driver, :state, :backups, :log, :settings

    # name: of its folder and files. Two engines in one world need two.
    def initialize(driver, root, docker_env, name: "belay")
      @driver, @root, @docker_env, @name = driver, root, docker_env, name
      @state, @backups, @log = "#{root}/#{name}/state", "#{root}/#{name}/backups", "#{root}/#{name}.log"
      @settings = {}
    end

    # clock: what the clock on the wall of this server shows when the engine starts, or up to a minute less.
    def start(clock: "15:00:00")
      write_settings
      @behind = behind(clock)
      @pid = Process.spawn(env(clock), *@driver.command("engine"), :chdir => @root, :pgroup => true, :in => :close, %i[out err] => [log, "a"])
      settle
    end

    # A second one beside it, until it gives up. Returns what it said, or nil when it did not give up.
    def start_another(seconds: 8)
      said = "#{@root}/another.log"
      pid = Process.spawn(env("15:00:00"), *@driver.command("engine"), :chdir => @root, :pgroup => true, :in => :close, %i[out err] => [said, "w"])
      (seconds * 10).times do
        return File.read(said) if Process.wait(pid, Process::WNOHANG)
        sleep 0.1
      end
      kill_family(pid)
      nil
    end

    def configure(**settings) = @settings = settings

    def write_settings
      everything = {box: "testbox", state:, backups:, socket:}.merge(@settings)
      everything[:schedule] = {time: "10:30", wait_days: 0}.merge(@settings.fetch(:schedule, {}))
      File.write(settings_file, JSON.parse(JSON.generate(@driver.settings(everything))).to_yaml)
    end

    # Lets time pass until the clock on the wall shows this.
    def wait_until(clock)
      seconds = (seconds_of(clock) - utc + @behind) % 86_400
      sleep(seconds) if seconds < 43_200 # otherwise it was then already
    end

    def stop
      return unless @pid
      Process.kill(:TERM, @pid)
      Process.wait(@pid)
      @pid = nil
    end

    # SIGKILL for the engine and everything it started, as systemd does it.
    def kill
      kill_family(@pid) if @pid
      @pid = nil
    end

    def running? = !@pid.nil?

    def restart(**)
      stop
      start(**)
    end

    def command(*words, input: nil) = Shell.run(*@driver.command(*words), env: env("15:00:00"), dir: @root, input:)

    def ask(action, **arguments)
      answer = UNIXSocket.open(socket) do |line|
        line.puts(JSON.generate(@driver.question(action, arguments)))
        JSON.parse(line.gets || raise(EOFError, "the engine closed the line"))
      end
      @driver.answer(action, answer)
    end

    def ask!(action, **arguments)
      answer = ask(action, **arguments)
      raise "Belay said no to #{action}: #{answer["error"]}" unless answer["ok"]
      answer
    end

    def overview = ask!("overview")
    def service(id) = ask!("service", service: id.to_s)
    def run(id) = ask!("run", run: id)

    # Has all services looked at, and waits for the end of that and of everything that follows from it.
    def look
      ask!("check")
      settle
    end

    def finished(run, seconds: 240)
      patiently(seconds, "run #{run} did not end") { (found = self.run(run)) && ENDED.include?(found["status"]) && found }
    end

    # The engine answers before it has finished what a crash left behind. A look comes after that, so it tells when all is done.
    def settle(seconds: 120)
      patiently(20, "the engine does not answer") { ask("check") if File.socket?(socket) }
      quiet = 0
      patiently(seconds, "the engine does not come to rest") do
        quiet = resting? ? quiet + 1 : 0
        quiet > 2
      end
    end

    def last_words = File.exist?(log) ? File.readlines(log).last(15).join : "it said nothing"

    def forget_everything = Dir.glob("#{state}/belay.db*").each { File.delete(it) }

    private

    def resting?
      now = overview
      now["halted"] || (!now["checking"] && now["checked_at"] && now["running"].nil? && now["queue"].empty?)
    end

    def socket = "#{@root}/#{@name}.sock"
    def settings_file = "#{@root}/#{@name}.yml"

    def env(clock) = {**@docker_env, **@driver.env, "BELAY_CONFIG" => settings_file, "TZ" => zone(clock)}

    # A time zone in which it is that time now. So a scenario never waits for half past ten, and never runs into midnight.
    def zone(clock)
      seconds = behind(clock)
      format("ACC%s%d:%02d", (seconds.negative? ? "-" : "+"), seconds.abs / 3600, seconds.abs / 60 % 60)
    end

    # In whole minutes, because the written form of a time has no room for a zone with seconds.
    def behind(clock)
      seconds = (utc - seconds_of(clock)).ceildiv(60) * 60
      seconds -= 86_400 if seconds > 43_200
      seconds += 86_400 if seconds < -43_200
      seconds
    end

    def utc = seconds_of(Time.now.utc.strftime("%T"))

    def seconds_of(clock) = clock.split(":").map(&:to_i).reduce { |sum, part| sum * 60 + part }

    # Stopped first, so that it cannot go on while its children are being looked up.
    def kill_family(pid)
      Process.kill(:STOP, pid)
      children = Shell.run!("ps", "-axo", "pid=,ppid=").lines.map { it.split.map(&:to_i) }.group_by(&:last)
      family = [pid]
      family.each { |parent| family.concat(children.fetch(parent, []).map(&:first)) }
      family.each do |member|
        Process.kill(:KILL, member)
      rescue Errno::ESRCH
        nil
      end
      Process.wait(pid)
    end

    def patiently(seconds, complaint)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      loop do
        found = begin
          yield
        rescue SystemCallError, EOFError
          nil
        end
        return found if found
        gone = @pid && Process.wait(@pid, Process::WNOHANG)
        @pid = nil if gone
        raise "the engine ended by itself:\n#{last_words}" if gone
        raise "#{complaint} after #{seconds} s:\n#{last_words}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.15
      end
    end
  end
end
