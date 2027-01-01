# frozen_string_literal: true

module Belay
  class Settings
    # Goes through belay.yml once, from top to bottom, and collects every problem on the way.
    class Reading
      # By its digest, because it sees the data of every service as root.
      HELPER = "curlimages/curl:8.16.0@sha256:463eaf6072688fe96ac64fa623fe73e1dbe25d8ad6c34404a669ad3ce1f104b6"
      KNOWN = %w[box state backups socket helper_image github_token_file schedule notify reader registries plugins services].freeze
      DAYS = %w[sunday monday tuesday wednesday thursday friday saturday].freeze # in the order of Time#wday
      LONGEST_SOCKET = 100 # bytes; the operating system cuts off a little later, and its error explains nothing

      def initialize(text, where:)
        @text, @where, @problems = text, where, []
      end

      def settings
        names = OldNames.new(@problems)
        values = names.update_file(Document.new(@text, where: @where, problems: @problems).to_h)
        found = read(Section.new(values, "", @problems).only(*KNOWN), names)
        return found if @problems.empty?
        problems = @problems.uniq.map { Secret.hide(it) }
        raise Fail, "#{@where} has #{problems.size} problem#{"s" if problems.size > 1}:\n- #{problems.join("\n- ")}"
      end

      private

      def read(top, names)
        state = top.path("state", "/var/lib/belay", like: "/var/lib/belay")
        timing = top.section("schedule").only("time", "days", "quiet", "wait_days", "check_hours")
        wait = timing.number("wait_days", 3, from: 0)
        Settings.new(
          box: top.text("box", "this server"), state:,
          backups: top.path("backups", File.join(state, "backups"), like: "/srv/backups/belay"),
          socket: socket(top, state),
          helper_image: top.text("helper_image", HELPER),
          github_token_file: top.path("github_token_file", like: "/etc/belay/secrets/github"),
          schedule: schedule(timing),
          check_every: (timing.number("check_hours", 6, from: 0.1) * 3600).to_i,
          reader: reader(top), messengers: Messengers.new(top.section("notify")).to_h, registries: Registries.new(top.section("registries")).to_h,
          plugins: plugins(top), services: services(top, names, wait)
        )
      end

      def socket(top, state)
        path = top.path("socket", File.join(state, "run", "engine.sock"), like: "/var/lib/belay/run/engine.sock")
        return path if path.bytesize <= LONGEST_SOCKET
        top.problem("socket is a path of #{path.bytesize} characters, and the system allows #{LONGEST_SOCKET}. Write a shorter one, " \
          "such as socket: /run/belay/engine.sock")
      end

      def schedule(timing)
        at = clock(timing, "time", timing.text("time", "10:30")) || "10:30"
        Domain::Schedule.new(at:, days: days(timing), quiet: quiet(timing))
      rescue Fail => e
        timing.problem("time: #{e.message}. Choose another time, or other quiet hours")
        Domain::Schedule.new
      end

      def days(timing)
        names = timing.list("days", DAYS, like: %w[mon tue wed])
        timing.problem("days is empty, so nothing would ever be updated. Name a day, or take the line away") if names.empty?
        numbers = names.filter_map do |name|
          day = DAYS.index { name.size >= 3 && it.start_with?(name.downcase) }
          day || timing.problem("days: '#{name}' is not a day; choose from #{DAYS.rotate.map { it[0, 3] }.join(", ")}")
        end
        numbers.empty? ? [0] : numbers.uniq # there is a problem already; any day will do to go on
      end

      def quiet(timing)
        timing.list("quiet", like: ["02:00-06:00"]).filter_map do |range|
          from, to, more = range.split("-").map(&:strip)
          next timing.problem("quiet: '#{range}' must be two times, such as \"02:00-06:00\"") if to.nil? || more
          next unless clock(timing, "quiet", from) && clock(timing, "quiet", to)
          next timing.problem("quiet: '#{range}' ends when it begins, so it does nothing") if from == to
          [from, to]
        end
      end

      def clock(timing, name, text)
        return text if /\A([01]?\d|2[0-3]):[0-5]\d\z/.match?(text)
        timing.problem("#{name}: '#{text}' is not a time; write it like \"10:30\"")
      end

      def reader(top)
        inside = top.section("reader").only("enabled", "command", "model", "max_usd", "timeout", "env_file")
        Reader.new(
          enabled: inside.yes?("enabled", !inside.values.empty?),
          command: inside.text("command", "claude"), model: inside.text("model", "sonnet"),
          max_usd: inside.number("max_usd", 1, from: 0.01), timeout: inside.number("timeout", 900, from: 1, whole: true),
          env_file: inside.path("env_file", like: "/etc/belay/secrets/claude.env")
        )
      end

      def plugins(top)
        known = [Registries::PUBLIC, Registries::DIRECT, *top.section("registries").values.keys]
        top.section("plugins").named_plugins do |name, inside|
          inside.only("from", "settings", "secrets")
          secrets = inside.section("secrets")
          Plugin.new(
            from: inside.choice("from", nil, *known)&.to_s,
            settings: inside.section("settings").for_plugin(name),
            secrets: secrets.values.keys.to_h { [it, secrets.secret(it, like: "/etc/belay/secrets/#{name}-#{it}")] }
          )
        end
      end

      def services(top, names, wait)
        found = top.section("services").sections.to_h do |id, inside|
          values = names.update_service(inside.values, "#{id}: ")
          [id, ServiceEntry.new(id, Section.new(values, "#{id}: ", @problems), wait:).service]
        end
        Clashes.new(found.values).each { @problems << it }
        found
      end
    end
  end
end
