# frozen_string_literal: true

require "socket"

module Belay
  # Stands in for the real command line while the installation is tested. Its engine takes three seconds to stop, as if an update
  # were running, and then needs a file of Belay that it has not loaded yet.
  module CLI
    DIARY = "/var/lib/belay/diary"

    def self.start(words)
      return puts("belay #{ReleaseInfo::VERSION}") if words == ["--version"]
      abort "this version is broken" if File.exist?("/etc/belay/break-#{ReleaseInfo::VERSION}")
      stop = false
      trap("TERM") { stop = true }
      door = UNIXServer.new("/var/lib/belay/run/engine.sock").tap { share(it.path) }
      note "started as #{Process.uid}"
      sleep 0.1 until stop
      sleep 3
      note "finished, with #{File.realpath(Object.const_source_location("Belay::Domain::Version").first)[/releases\/[^\/]+/]}"
      File.unlink(door.path)
    end

    # Like the real engine: for its own user, and the group of the web page.
    def self.share(path)
      {path => 0o660, File.dirname(path) => 0o750}.each do |door, mode|
        File.chown(nil, Integer(ENV.fetch("BELAY_SOCKET_GID")), door)
        File.chmod(mode, door)
      end
    end

    def self.note(text) = File.write(DIARY, "#{ReleaseInfo::VERSION} #{text}\n", mode: "a")
  end
end
