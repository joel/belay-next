# frozen_string_literal: true

module Belay
  class Settings
    # One entry under services, turned into a Domain::Service.
    class ServiceEntry
      KNOWN = %w[title about group link why mode wait_days hurry majors major keep dir file update with data ignore check counts
        commands may_change ready_seconds stable_seconds image tag only github versions running warnings].freeze

      # wait: days between a release and its installation, unless the service has its own
      def initialize(id, section, wait:)
        @id, @section, @wait = id, section.only(*KNOWN), wait
      end

      def service
        name_is_simple
        mode = @section.choice("mode", :manual, "auto", "manual", "watch")
        (mode == :watch) ? can_be_watched : can_be_updated
        can_hurry(mode)
        Domain::Service.new(id: @id, mode:, **looks, **rules, **project, **proof, **sources)
      end

      private

      def name_is_simple
        return if /\A[a-z0-9][a-z0-9-]{0,40}\z/.match?(@id)
        @section.problem("the name of a service has small letters, digits and dashes only, and at most 41 of them")
      end

      def can_be_watched
        unless @section.given?("running")
          @section.problem("a watched service needs running, which tells its version, such as running: { container: #{Flow.write(@id)} }")
        end
        return if %w[image github versions].any? { @section.given?(it) }
        @section.problem("a watched service needs image, github or versions, so that Belay knows the newest version")
      end

      def can_be_updated
        @section.problem("dir is missing: write the full path of the folder with the compose file") unless @section.given?("dir")
        unless @section.given?("update")
          @section.problem("update is missing: list the compose services that carry the version, such as update: [web]")
        end
        unless @section.given?("data")
          @section.problem("no backup, no update: list under data what it stores, or write data: none")
        end
        check = @section.section("check")
        return if check.given?("url") || check.given?("log_fail")
        @section.problem("check needs a url (or log_fail), because running is not the same as working")
      end

      def can_hurry(mode)
        return if mode == :auto || @section.values["hurry"] != "critical"
        @section.problem("hurry needs mode: auto, because nothing goes in by itself otherwise")
      end

      def looks
        {title: @section.text("title", @id), about: @section.text("about"), group: @section.text("group"),
         link: @section.url("link"), why: @section.text("why")}
      end

      def rules
        {
          wait: (@section.number("wait_days", @wait, from: 0) * 86_400).to_i,
          hurry: @section.choice("hurry", :never, "never", "critical"),
          majors: @section.choice("majors", :auto, "auto", "ask"),
          major_parts: @section.number("major", from: 1, to: 4, whole: true),
          keep: @section.number("keep", 3, from: 1, whole: true)
        }
      end

      def project
        updates = @section.list("update", like: %w[web]).uniq
        {
          folder: folder, file: @section.text("file"), updates:,
          companions: @section.list("with", like: %w[db]).uniq - updates,
          data: data, ignore: @section.list("ignore", like: %w[./cache])
        }
      end

      # Two ways to write one folder must count as one, or two services would overwrite each other's pins.
      def folder
        written = @section.path("dir", like: "/srv/apps/photos") or return
        Pathname(written).cleanpath.ascend do |there|
          return there.realpath.join(Pathname(written).cleanpath.relative_path_from(there)).to_s if there.exist?
        end
      end

      def data
        return [] if @section.values["data"] == "none"
        @section.list("data", like: %w[./files volume:db])
      end

      def proof
        {
          check: check, counts: counts, commands: commands, may_change: may_change,
          ready_seconds: @section.number("ready_seconds", 600, from: 1, whole: true),
          stable_seconds: @section.number("stable_seconds", 60, from: 0, whole: true)
        }
      end

      def check
        inside = @section.section("check").only("url", "host", "status", "contains", "log_fail", "plugins")
        unless inside.given?("url")
          %w[host status contains].each { inside.problem("#{it} says what the url must answer, so it needs url") if inside.given?(it) }
        end
        Domain::Check.new(url: inside.url("url"), host: inside.text("host"), status: status(inside),
          contains: inside.text("contains"), log_fail: inside.pattern("log_fail"), plugins: inside.plugins("plugins"))
      end

      def status(check)
        codes = Array(check.values["status"])
        return codes if codes.all? { it.is_a?(Integer) && it.between?(100, 599) }
        check.problem("status must be a number such as 200, or a list such as [200, 403]")
        []
      end

      def counts
        @section.blocks("counts").map do |entry|
          entry.only("in", "run", "what")
          entry.problem("in is missing: name the compose service in which the command runs") unless entry.given?("in")
          entry.problem("run is missing: write the command that prints the number, as a list") unless entry.given?("run")
          service = entry.text("in")
          Domain::Count.new(service:, command: entry.command("run", like: %w[count-rows]), what: entry.text("what", "the count in #{service}"))
        end
      end

      def commands
        inside = @section.section("commands")
        inside.values.keys.to_h do |name|
          inside.problem("#{name} is empty: write the command as a list") unless inside.given?(name)
          [name, inside.command(name, like: %w[app migrate])]
        end
      end

      def may_change
        names = @section.list("may_change", like: %w[MAIL_HOST])
        names.grep_v(/\A[A-Za-z_]\w{0,80}\z/).each { @section.problem("may_change: '#{it}' is not the name of a variable") }
        names
      end

      def sources
        {
          image: image, tags: tags, github: github, versions: @section.plugins("versions"),
          running: (running if @section.given?("running")), warnings: @section.plugins("warnings", off: true)
        }
      end

      def image
        written = @section.text("image") or return
        ref = Domain::ImageRef.parse(written)
        return written unless ref.tag || ref.digest
        @section.problem("image is a name without a version; write image: #{ref.repository}, and choose versions with tag and only")
      end

      def tags
        Domain::TagPattern.new(@section.text("tag", "{v}"), only: @section.pattern("only"))
      rescue Fail => e
        @section.problem(e.message)
        Domain::TagPattern.new
      end

      def github
        @section.shaped("github", %r{\A[\w.-]+/[\w.-]+\z}, "must be owner/repository, without https://github.com/")
      end

      def running
        inside = @section.section("running").only("container", "run", "url", "command", "plugin", "match")
        ways = %w[container url command plugin].select { inside.given?(it) }
        inside.problem("name exactly one of container, url, command and plugin") unless ways.one?
        inside.problem("run is a command inside a container, so it needs container") if inside.given?("run") && !inside.given?("container")
        plugin = inside.plugins("plugin")
        inside.problem("plugin: name one plugin only") if plugin.size > 1
        Domain::Probe.new(
          container: inside.text("container"), run: inside.command("run", like: %w[app --version]), url: inside.url("url"),
          command: inside.command("command", like: %w[app --version]), plugin:, match: match(inside)
        )
      end

      def match(inside)
        pattern = inside.pattern("match") or return
        return pattern if Regexp.new("#{pattern}|").match("").size > 1
        inside.problem("match must have the version in round brackets, such as 'version: ([0-9.]+)'")
      end
    end
  end
end
