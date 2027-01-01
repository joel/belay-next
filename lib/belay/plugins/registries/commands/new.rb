# frozen_string_literal: true

require "fileutils"

module Belay
  module Plugins
    class Registries
      module Commands
        # A folder for a registry, and a key that is not in it. Whoever has the key can put programs on all servers that trust it.
        class New < Plugins::Commands::Command
          USAGE = "Usage: belay registry new FOLDER [--key FILE]"
          WORDS = [1].freeze

          private

          def options(parser) = parser.on("--key FILE", "where to put the private key; ~/.config/belay/NAME.key if you do not say") { @key = it }

          def work(folder)
            name = File.basename(File.expand_path(folder))
            raise Refuse, "the folder gives the registry its name, so it needs small letters, digits and dashes, such as home-plugins, and not '#{name}'" unless ManifestReader::NAME.match?(name)
            raise Refuse, "a registry cannot be called #{name}, because that word has a meaning already. Choose another name for the folder" unless Public.name_free?(name, [])
            raise Refuse, "#{folder} is there already, and it is not empty" if File.exist?(folder) && !(File.directory?(folder) && Dir.empty?(folder))
            FileUtils.mkdir_p(folder)
            key = Key.name(make_key(File.expand_path(@key || "~/.config/belay/#{name}.key"), File.realpath(folder)))
            File.write(File.join(folder, Workplace::FILE), registry(name, key))
            File.write(File.join(folder, "README.md"), readme(name, key))
            say "Your registry is in #{folder}, and its key in #{@place}.", "",
              "Keep the key away from the folder, and keep a copy of it in a safe place. Whoever has it can bring programs to everybody who trusts this registry.",
              "Without it, nobody can sign a new list, and everybody has to change their belay.yml.", "",
              "Its public half, which everybody may know: #{key}", "", "Take a plugin in:", "", "  belay registry add #{folder} PLUGIN", "  belay registry build #{folder} --key #{@place}"
            0
          end

          def make_key(path, folder)
            FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
            @place = File.join(File.realpath(File.dirname(path)), File.basename(path))
            raise Refuse, "the key must not be inside of the registry, where it would be published one day. Choose another place with --key" if @place.start_with?("#{folder}/")
            key = Key.generate
            File.write(@place, key.private_to_pem, mode: File::WRONLY | File::CREAT | File::EXCL, perm: 0o600)
            key
          rescue Errno::EEXIST
            raise Refuse, "#{path} is there already, and a key is never written over. Choose another place with --key"
          end

          def registry(name, key)
            <<~TEXT
              name: #{name}
              title: #{name.tr("-", " ").capitalize}
              about: Plugins for our servers
              # homepage: https://git.example.org/me/#{name}
              expires_days: 90 # build it again before that, so that nobody can show an old list for ever
              # public: true   # refuses plugins that say private: true
              key: #{key}
            TEXT
          end

          def readme(name, key)
            <<~TEXT
              # #{name}

              A registry of plugins for [Belay](https://github.com/joel/belay-next). Put these lines into your `belay.yml`, with the address where it is served:

              ```yaml
              registries:
                #{name}: { url: "https://plugins.example.org/", key: "#{key}" }
              ```

              Then `belay plugin search` shows what there is. `belay registry check ADDRESS` prints these lines for any registry.

              What gets served is the folder `published`, or the branch `published` of a git repository with the content of that folder.
            TEXT
          end
        end
      end
    end
  end
end
