# frozen_string_literal: true

require "securerandom"

module Belay
  module Docker
    # A service as Docker sees it. The live one and its copy take the same orders, so that a rehearsal proves the real thing.
    #
    # A subclass says how to call Compose, which model counts, and how to reach the service from inside.
    class Stack
      attr_reader :service, :data

      def initialize(service, daemon) = (@service, @daemon = service, daemon)

      def compose(*words, **) = raise(NotImplementedError)
      def model = raise(NotImplementedError)
      def project_name = raise(NotImplementedError)
      def probe = raise(NotImplementedError)

      # {compose service => [inspected containers]} for every member, also those without one
      def containers
        found = @daemon.containers(project_name)
        @service.members.to_h { [it, found.fetch(it, [])] }
      end

      # Without a restart policy, because Docker would otherwise start them again when the server starts: for example the
      # version that just failed, on data that was just put back.
      def stop
        policies
        containers.values.flatten.each { @daemon.restart_policy(it["Id"], "no") unless policy_of(it) == "no" }
        compose("stop", *@service.members)
      end

      # Starts what the others depend on first, and waits for it. Never downloads: every image is already here.
      def up
        first, last = @service.companions, @service.updates
        first, last = last, first if first.any? { depends_on(it).intersect?(@service.updates) } # a database is updated, and the app waits for it
        start(first, wait: true)
        start(last)
        give_back_policies
      end

      # A command such as a migration, in its own container of the new version. The container never outlives this call.
      def run_once(compose_service, words)
        start(@service.companions, wait: true)
        name = "belay-once-#{SecureRandom.hex(4)}"
        compose("run", "--rm", "--no-deps", "-T", "--name", name, "--label", "#{Daemon::HELPER}=1", compose_service, *words, timeout: 3600)
      ensure
        @daemon.try("rm", "-f", name) if name
      end

      # Where its data lies: folders of the server, and names of volumes.
      def places = data.places

      def save_data(folder) = data.save(folder)

      def restore_data(folder, saved) = data.restore(folder, saved)

      # Whether the data is, to the last byte, what was saved then.
      def holds?(saved) = data.same?(saved)

      # Whether Docker itself answers.
      def reachable? = @daemon.reachable?

      def size = data.size

      def observe(since:) = Observer.new(self, @daemon, since:)

      # An answer of this service, for the checks of plugins.
      def fetch(url) = probe.get(url)

      # The numbers that may never fall, in the order of belay.yml.
      def counts
        @service.counts.map do |count|
          number = compose("exec", "-T", count.service, *count.command).scan(/\d+/).last
          raise Fail, "the count in #{count.service} gave no number" unless number
          number.to_i
        end
      end

      def logs(tail: 200)
        containers.flat_map { |name, all| all.map { "=== #{name}\n#{@daemon.logs(it["Id"], tail:)}" } }.join("\n")
      end

      private

      def start(names, wait: false)
        return if names.empty?
        compose("up", "-d", "--no-deps", "--pull", "never", *(["--wait", "--wait-timeout", "300"] if wait), *names)
      end

      def depends_on(name) = (model["services"][name]["depends_on"] || {}).keys

      # {compose service => what Docker does with it when the server starts}, as it was before Belay touched anything.
      # A container without a policy can be what a crash left behind, so the compose file has the last word about it.
      def policies
        @policies ||= containers.to_h do |name, all|
          now = all.map { policy_of(it) }.find { it != "no" }
          [name, now || written_policy(model["services"][name])]
        end
      end

      def written_policy(service)
        rule = service.dig("deploy", "restart_policy")
        return service["restart"] || "no" if service["restart"] || rule.nil?
        case rule["condition"]
        when "none" then "no"
        when "on-failure" then ["on-failure", rule["max_attempts"]].compact.join(":")
        else "always"
        end
      end

      public

      # Compose gives a new container the right policy. One that it only started again still has none.
      def give_back_policies
        containers.each do |name, all|
          wanted = policies.fetch(name, "no")
          all.each { @daemon.restart_policy(it["Id"], wanted) if policy_of(it) == "no" && wanted != "no" }
        end
      end

      private

      def policy_of(container)
        name, tries = container.dig("HostConfig", "RestartPolicy").values_at("Name", "MaximumRetryCount")
        return "no" if name.to_s.empty?
        (name == "on-failure" && tries.to_i.positive?) ? "on-failure:#{tries}" : name
      end
    end
  end
end
