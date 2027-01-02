# frozen_string_literal: true

require "uri"

module Belay
  module Plugins
    module Commands
      # For authors: looks at a plugin as the keepers of a registry will, and prints the link that proposes it. Everything that
      # needs no repository is looked at first. Nothing is sent: the author opens the link, and presses the button there.
      class Publish < Command
        USAGE = "Usage: belay plugin publish FOLDER [--to ADDRESS] [--dry-run] [--yes]"
        WORDS = [1].freeze
        SHOWN = 20
        PUBLIC_REPOSITORY = "The files must be in a public https repository, where everybody can fetch them."
        SOMEWHERE = Data.define(:url, :commit, :inside) # for --dry-run, before there is a repository

        private

        def options(parser)
          @to = Registries::Public::REPOSITORY
          parser.on("--to ADDRESS", "the repository of another registry, such as https://git.example.org/team/plugins") { @to = it.chomp("/") }
          parser.on("--dry-run", "show the entry and the proposal, without a link and without fetching your repository") { @dry = true }
          parser.on("--yes", "do not ask about addresses and names that may be private") { @yes = true }
        end

        def work(folder)
          raise Refuse, "--to must be an address that starts with https://" unless Registries::ListReader::ADDRESS.match?(@to)
          here = Manifest.read(folder)
          raise Refuse, "#{here.name} says private: true in its plugin.yml, so it is not for others" if here.private
          refresh if public?
          return 1 unless fit?(folder, here)
          return rehearse(folder, here) if @dry
          return say("Nothing was proposed.") || 1 unless nothing_private?(folder)
          say "", PUBLIC_REPOSITORY
          source = Source.new(address(folder))
          name = taken_by_others(here, source)
          return say(name) || 1 if name
          fetch_and_propose(folder, source)
        end

        # All that can be said about a folder, shown at once. True when nothing stands in the way.
        def fit?(folder, manifest)
          wrong = Registries::Standards.objections(folder, manifest, public: true) + Registries::Standards.missing(folder, manifest) + taken(manifest)
          say Mistakes.new("This is missing before others can have it", wrong).message, "" if wrong.any?
          passed = tested?(folder)
          say "", "Its tests did not pass." unless passed
          fit = wrong.empty? && passed
          show_private(Telltales.in(folder)) unless fit && !@dry
          say "", "Nothing was proposed." unless fit
          fit
        end

        def rehearse(folder, manifest)
          say "", PUBLIC_REPOSITORY
          source = begin
            Source.new(address(folder))
          rescue Refuse => e
            say "Not there yet: #{e.message}"
            nil
          end
          name = source ? taken_by_others(manifest, source) : name_in_use(manifest)
          say "", name if name
          source ||= SOMEWHERE.new(url: "https://example.invalid/YOUR-NAME/YOUR-REPOSITORY", commit: "THE-40-CHARACTERS-OF-YOUR-COMMIT", inside: nil)
          say "", "Nothing was fetched or sent. This would be the file plugins/#{manifest.name}/#{manifest.version}.yml in #{@to}:", "", entry(folder, source)
          (name && source.url !~ %r{\Ahttps://example\.invalid/}) ? 1 : 0
        end

        # Everything is looked at as it was fetched, because that is what the others get.
        def fetch_and_propose(folder, source)
          say source.announcement
          reached = false
          source.open do |files|
            reached = true
            next 1 unless as_here?(folder, files)
            manifest = Manifest.read(files)
            name = taken_by_others(manifest, source)
            next say(name) || 1 if name
            link(manifest, entry(files, source))
            0
          end
        rescue Fail => e
          raise if reached
          raise Refuse, "nobody else can fetch this commit from #{source.url}. Push it (git push), and make the repository public. #{e.message[/fatal: [^\n]*/]}".rstrip
        end

        # Files that git ignores are here, and not there.
        def as_here?(folder, files)
          return true if Folder.new(files).digest == Folder.new(folder).digest
          say "", "What was fetched is not what is in your folder, for example because git ignores a file. So the fetched files are looked at again.", ""
          fit?(files, Manifest.read(files)) && nothing_private?(files)
        end

        # The address of the commit that is checked out, as everybody can fetch it.
        def address(folder)
          top = repository(folder)
          commit = git(folder, "rev-parse", "--verify", "HEAD") or raise Refuse, "its repository has no commit yet. Make one: git add . && git commit -m \"A plugin\""
          if git(folder, "status", "--porcelain", "--", ".")
            raise Refuse, "not everything is committed yet: git status shows what. Then: git add . && git commit -m \"What changed\" && git push"
          end
          remote = git(folder, "remote", "get-url", "origin") or
            raise Refuse, "its repository has no remote called origin. Make an empty public repository, then: git remote add origin https://github.com/YOU/NAME.git && git push -u origin HEAD"
          inside = File.realpath(folder).delete_prefix(File.realpath(top)).delete_prefix("/")
          "#{open_address(remote)}##{commit}#{":#{inside}" unless inside.empty?}"
        end

        def repository(folder)
          found = Belay::Command.new.call("git", "rev-parse", "--show-toplevel", dir: folder, timeout: 20)
          return found.out.strip if found.ok?
          raise Refuse, "git cannot read the repository of #{folder}: #{PlainText.line(found.err.lines.first.to_s, 200)}" unless found.err.include?("not a git repository")
          raise Refuse, "#{folder} is in no git repository. Begin one there: git init && git add . && git commit -m \"A plugin\""
        end

        # git@host:me/plugin.git is how the author gets in. Everybody else takes https, and a login never goes along.
        def open_address(remote)
          host, path = remote.match(%r{\A(?:https?://|ssh://)(?:[^@/]*@)?([^/:]+)(?::\d+)?/(.+)\z})&.captures || remote.match(%r{\A[^@/]+@([^:/]+):(.+)\z})&.captures
          raise Refuse, "the remote origin is not an address that others can fetch over https. Set the public one: git remote set-url origin https://github.com/YOU/NAME.git" unless host
          "https://#{host}/#{path.delete_suffix("/").delete_suffix(".git")}"
        end

        def git(folder, *words) = Belay::Command.new.call("git", *words, dir: folder, timeout: 20).then { it.out.strip if it.ok? && !it.out.strip.empty? }

        def tested?(folder)
          report = Kit::Report.new(@desk.out)
          checks = Kit::Conformance.new(folder, sandbox: @desk.sandbox).call { report.call(it) }
          report.finish(checks)
          checks.none?(&:wrong?)
        end

        def public? = @to == Registries::Public::REPOSITORY

        def listing(manifest) = (@desk.registries[Registries::Public::NAME]&.list&.find(manifest.name) if public?)

        # Only the public list is known here. Another registry is looked at by its keepers.
        def taken(manifest)
          return [] unless public?
          unless @desk.registries[Registries::Public::NAME]&.list
            say "Whether version #{manifest.version} is new could not be checked: there is no list of the public registry here.", ""
            return []
          end
          published = listing(manifest)&.versions&.any? { it.version == manifest.version }
          published ? ["#{manifest.name} #{manifest.version} was published already. Raise the version"] : []
        end

        def taken_by_others(manifest, source)
          there = listing(manifest)
          return if there.nil? || there.source == source.url
          "the name #{manifest.name} belongs to a plugin from #{there.source || "the registry itself"} there. Choose another name. If the project has moved, write to the keepers"
        end

        # Without a repository nobody can tell whether the plugin of that name is this one.
        def name_in_use(manifest)
          there = listing(manifest) or return
          "The name #{manifest.name} is in the public registry already, for a plugin from #{there.source || "the registry itself"}. If that is not yours, choose another."
        end

        def show_private(found)
          return if found.empty?
          say "", "Everybody will be able to read this, for ever:", ""
          found.first(SHOWN).each { |name, line, kind, text| say "  #{"#{name}:#{line}".ljust(34)}#{kind}: #{text}" }
          say "  … and #{found.size - SHOWN} more" if found.size > SHOWN
          say ""
        end

        def nothing_private?(folder)
          found = Telltales.in(folder)
          show_private(found)
          found.empty? || @yes || yes?("Is that meant for everybody?")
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
