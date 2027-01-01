# frozen_string_literal: true

require "uri"

module Belay
  module Plugins
    module Commands
      # For authors: looks at a plugin as the keepers of a registry will, and prints the link that proposes it. Nothing is sent: the
      # author opens the link, and presses the button there.
      class Publish < Command
        USAGE = "Usage: belay plugin publish FOLDER [--to ADDRESS] [--yes]"
        WORDS = [1].freeze
        SHOWN = 20

        private

        def options(parser)
          @to = Registries::Public::REPOSITORY
          parser.on("--to ADDRESS", "the repository of another registry, such as https://git.example.org/team/plugins") { @to = it.chomp("/") }
          parser.on("--yes", "do not ask about addresses and names that may be private") { @yes = true }
        end

        def work(folder)
          raise Refuse, "--to must be an address that starts with https://" unless Registries::ListReader::ADDRESS.match?(@to)
          here = Manifest.read(folder)
          raise Refuse, "#{here.name} says private: true in its plugin.yml, so it is not for others" if here.private
          source = Source.new(address(folder))
          say source.announcement
          reached = false
          source.open { |files| (reached = true) && propose(files, source) }
        rescue Fail => e
          raise if reached || source.nil?
          raise Refuse, "nobody else can fetch this commit from #{source.url}. Push it, and look whether the repository is public. #{e.message}"
        end

        # The address of the commit that is checked out, as everybody can fetch it.
        def address(folder)
          top = git(folder, "rev-parse", "--show-toplevel") or raise Refuse, "#{folder} is in no git repository. Others fetch a plugin from there"
          remote = git(folder, "remote", "get-url", "origin") or raise Refuse, "its repository has no remote called origin, so nobody knows where to fetch it"
          raise Refuse, "not everything is committed yet: git status shows what" if git(folder, "status", "--porcelain", "--", ".")
          commit = git(folder, "rev-parse", "HEAD") or raise Refuse, "its repository has no commit yet"
          inside = File.realpath(folder).delete_prefix(File.realpath(top)).delete_prefix("/")
          "#{open_address(remote)}##{commit}#{":#{inside}" unless inside.empty?}"
        end

        # git@host:me/plugin.git is how the author gets in. Everybody else takes https, and a login never goes along.
        def open_address(remote)
          host, path = remote.match(%r{\A(?:https?://|ssh://)(?:[^@/]*@)?([^/:]+)(?::\d+)?/(.+)\z})&.captures || remote.match(%r{\A[^@/]+@([^:/]+):(.+)\z})&.captures
          raise Refuse, "the remote origin is not an address that others can fetch over https" unless host
          "https://#{host}/#{path.delete_suffix("/").delete_suffix(".git")}"
        end

        def git(folder, *words) = Belay::Command.new.call("git", *words, dir: folder, timeout: 20).then { it.out.strip if it.ok? && !it.out.strip.empty? }

        # Everything is looked at as it was fetched, because that is what the others get.
        def propose(folder, source)
          manifest = Manifest.read(folder)
          wrong = Registries::Standards.objections(folder, manifest, public: true) + Registries::Standards.missing(folder, manifest) + taken(manifest, source)
          raise Mistakes.new("This is missing before others can have it", wrong) if wrong.any?
          return say("Nothing was proposed, because its tests did not pass.") || 1 unless tested?(folder)
          return say("Nothing was proposed.") || 1 unless nothing_private?(folder)
          link(manifest, entry(folder, source))
          0
        end

        def tested?(folder)
          report = Kit::Report.new(@desk.out)
          checks = Kit::Conformance.new(folder, sandbox: @desk.sandbox).call { report.call(it) }
          report.finish(checks)
          checks.none?(&:wrong?)
        end

        # What the public list says, when it was fetched already.
        def taken(manifest, source)
          listing = @desk.registries[Registries::Public::NAME]&.list&.find(manifest.name) if @to == Registries::Public::REPOSITORY
          return [] unless listing
          [
            ("#{manifest.name} #{manifest.version} was published already. Raise the version" if listing.versions.any? { it.version == manifest.version }),
            ("the name #{manifest.name} belongs to a plugin from #{listing.source || "the registry itself"} there. Choose another name. If the project has moved, write to the keepers" if listing.source != source.url)
          ].compact
        end

        def nothing_private?(folder)
          found = Telltales.in(folder)
          return true if found.empty?
          say "", "Everybody will be able to read this, for ever:", ""
          found.first(SHOWN).each { |name, line, kind, text| say "  #{"#{name}:#{line}".ljust(34)}#{kind}: #{text}" }
          say "  … and #{found.size - SHOWN} more" if found.size > SHOWN
          say ""
          @yes || yes?("Is that meant for everybody?")
        end

        def entry(folder, source)
          base, owner = source.url.match(%r{\A(https://[^/]+/([^/]+))})&.captures
          facts = {"source" => source.url, "commit" => source.commit, "path" => source.inside || ".", "digest" => Folder.new(folder).digest, "publisher" => {"name" => owner, "url" => base}.compact}
          Psych.dump(facts, line_width: -1).delete_prefix("---\n")
        end

        def link(manifest, entry)
          file = "plugins/#{manifest.name}/#{manifest.version}.yml"
          return say("", "Propose this as the file #{file} in #{@to}:", "", entry) unless @to.start_with?("https://github.com/")
          query = {filename: file, value: entry}.map { |name, value| "#{name}=#{URI.encode_uri_component(value)}" }.join("&")
          say "", "This link opens your proposal, filled in. Read it, and press the button there:", "", "  #{@to}/new/main?#{query}", "",
            "A machine tests it there, and the keepers of the registry read it."
        end
      end
    end
  end
end
