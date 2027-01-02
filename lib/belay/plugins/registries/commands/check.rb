# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Commands
        # Reads a registry from outside, as the Belay of somebody else will, and prints the lines that let one know it.
        class Check < Plugins::Commands::Command
          USAGE = "Usage: belay registry check ADDRESS [--login FILE] [--host-key KEY] [--key KEY]\nADDRESS is https://…, git@host:path, ssh://git@host:port/path, or a folder"
          WORDS = [1].freeze

          Login = Data.define(:file) # as belay.yml names a secret

          private

          def options(parser)
            @keys = []
            parser.on("--login FILE", "for https the value of the header Authorization, for git the private half of a deploy key") { @login = File.expand_path(it) }
            parser.on("--host-key KEY", "for git: what ssh-keyscan prints after the name of the server") { @host_key = it }
            parser.on("--key KEY", "the public key that you expect; twice for two of them") { @keys << it }
          end

          def work(address)
            url = place(address)
            text = Dir.mktmpdir("belay-registry-") { |folder| carrier(url, folder).index }
            signers = Envelope.signers(text)
            raise Refuse, "nobody has signed its list properly, so no Belay would believe it" if signers.empty?
            raise Refuse, "its list is signed by #{signers.join(" and ")}, and not by the key that you expect" if @keys.any? && (signers & @keys).empty?
            list = List.parse(Envelope.open(text, signers).list)
            tell(list, signers)
            lines(Signpost.new(name: list.name, url:, keys: @keys.any? ? signers & @keys : signers, login: @login, host_key: @host_key))
            (list.odd.any? || list.expired?(Time.now) || !name_free?(list, signers)) ? 1 : 0
          end

          def place(address)
            return File.realpath(address) if File.directory?(address)
            return address if Signpost.git?(address) || address.match?(/\Ahttps?:/)
            raise Refuse, "there is no folder #{address}, and it is no address that starts with https:// or git@"
          end

          def carrier(url, folder)
            if Signpost.git?(url)
              raise Refuse, "git needs --login with a deploy key, and --host-key with the key of the server" unless @login && @host_key
            end
            login = @login && Login.new(file: @login)
            Carriers.for("check", Address.new(url:, keys: [], login:, host_key: @host_key), keep: Keep.new(folder), reveal: ->(one) { File.read(one.file).strip }, wire: @desk.wire, command: Command.new)
          end

          def name_free?(list, signers) = Public.name_free?(list.name, signers)

          def tell(list, signers)
            say "#{list.title || list.name}: #{count(list.plugins.size, "plugin")} in #{count(list.plugins.sum { it.versions.size }, "version")}. List #{list.serial}#{", made on #{list.made.strftime("%Y-%m-%d")}" if list.made}."
            say "It is out of date since #{list.expires.strftime("%Y-%m-%d")}: its keeper has to build it again." if list.expired?(Time.now)
            say "It calls itself #{list.name}, and that name is taken, so no Belay takes its list. Its keeper has to choose another one." unless name_free?(list, signers)
            list.odd.each { say "  ! #{it}" }
          end

          # This program can only tell what the address says today. Whoever changed it would show a key of their own.
          def lines(signpost)
            say "", "These lines let a Belay know it:", "", signpost.to_s.gsub(/^/, "  "), ""
            signpost.advice.each { say PlainText.sentence(it) }
            say "Compare the key with the one that its keeper tells you in another way, such as by telephone. Whoever has that key can bring programs to your server." if @keys.empty?
          end
        end
      end
    end
  end
end
