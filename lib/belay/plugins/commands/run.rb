# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Asks one question by hand, in the real container and with the real web, and shows the whole conversation. With a file
      # from examples/ instead of a question, the recorded answers stand in for the web.
      class Run < Command
        USAGE = "Usage: belay plugin run NAME|FOLDER QUESTION|EXAMPLE [options]"
        WORDS = [2].freeze

        private

        def options(parser)
          @settings, @secrets, @service = {}, {}, {"id" => "example", "title" => "Example"}
          @type, @text, @moment, @data = "update.installed", "This is a test of Belay", "after", {}
          @id, @time, @running = nil, nil, nil
          parser.on("--set NAME=VALUE", "a setting; once for each") { @settings.store(*pair(it)) }
          parser.on("--secret NAME=FILE", "a file that holds a secret; once for each") { @secrets.store(*pair(it)) }
          parser.on("--service ID", "what the service is called") { name_service(it) }
          parser.on("--subject ID", "for an event: the service that it is about; the same as --service") { name_service(it) }
          parser.on("--url ADDRESS", "for a check: where the service answers, such as http://127.0.0.1:3000") { @url = it }
          parser.on("--running VERSION", "for warnings: say of each one whether it is about this version") { @running = version(it) }
          parser.on("--moment MOMENT", Contract::MOMENTS, "for a check: before or after the update; after if you do not say") { @moment = it }
          parser.on("--event TYPE", Domain::Event::TYPES.keys, "for an event: what happened; update.installed if you do not say") { @type = it }
          parser.on("--text SENTENCE", "for an event: the sentence") { @text = it }
          parser.on("--id ID", "for an event: its id, to send the same one twice; a new one if you do not say") { @id = it }
          parser.on("--time TIME", "for an event: when it happened, such as 2027-01-10T11:00:00Z; now if you do not say") { @time = time(it) }
          parser.on("--data NAME=VALUE", "for an event: one more field of its data; once for each") { @data.store(*fact(it)) }
        end

        def work(plugin, question)
          manifest, folder, given = find(plugin)
          return replay(manifest, folder, Kit::Example.read(example(folder, question))) if question.end_with?(".yml")
          raise OptionParser::InvalidArgument, "#{question}; the questions are #{Contract::QUESTIONS.join(", ")}" unless Contract::QUESTIONS.include?(question)
          secrets = (given&.secrets || {}).transform_values { @desk.reveal.call(it) }.merge(@secrets.transform_values { read(it) })
          about = (question == "event") ? {event:} : {service: Domain::Service.new(**@service.transform_keys(&:to_sym))}
          status = show(manifest) do |watcher|
            Talk.new(manifest, folder, sandbox: @desk.sandbox, wire: @desk.wire, settings: (given&.settings || {}).merge(@settings), secrets:, watcher:)
              .ask(question, door:, moment: @moment, **about)
          end
          raise Refuse, NO_ADDRESS if @address_missed
          status
        end

        NO_ADDRESS = "a check needs the address of the service, such as --url http://127.0.0.1:3000"
        private_constant :NO_ADDRESS

        def name_service(id) = @service = {"id" => id, "title" => id.capitalize}

        def version(text)
          Domain::Version[text]
        rescue Fail => e
          raise OptionParser::InvalidArgument, "#{text}; #{e.message}"
        end

        def time(text)
          Time.iso8601(text)
        rescue ArgumentError
          raise OptionParser::InvalidArgument, "#{text}; write a time such as 2027-01-10T11:00:00Z"
        end

        # The number of a run is a number. Everything else stays as written, because 1.10 is not 1.1.
        def fact(text)
          name, value = pair(text)
          return [name, value] unless name == "run"
          [name, Integer(value, 10, exception: false) || raise(OptionParser::InvalidArgument, "#{text}; a run is a number")]
        end

        # Seen from here, or from the folder of the plugin.
        def example(folder, path)
          [path, File.join(folder, path)].find { File.file?(it) } or raise Refuse, "there is no file #{path}, neither here nor in #{folder}"
        end

        def replay(manifest, folder, example)
          wire, settings = Kit::RecordedWire.new(example.web), example.settings_for(manifest)
          show(manifest) do |watcher|
            Talk.new(manifest, folder, sandbox: @desk.sandbox, wire:, settings: settings[:common], secrets: example.secrets, watcher:)
              .ask(example.ask, own: settings[:own], service: example.service, event: example.event, door: wire.door, moment: example.moment)
          end
        end

        # A plugin that was added runs as it was approved, with what belay.yml says; a folder runs as it is.
        def find(text)
          return [Manifest.read(text), text, nil] if File.directory?(text)
          entry, shipped = @desk.shelf.find(text), @desk.shelf.shipped_folder(text)
          return [Manifest.read(shipped), shipped, nil] if entry.nil? && shipped
          raise Refuse, "there is no folder #{text}, and no plugin with this name" unless entry
          objection = @desk.clearance.objection(entry)
          raise Refuse, objection if objection
          raise Refuse, "the files of #{text} changed after you approved them. Add it again: belay plugin add #{entry.source}" unless entry.untouched?
          [entry.manifest, entry.folder, @desk.given[text]]
        end

        def show(manifest)
          transcript = Kit::Transcript.new(@desk.out, manifest.name, running: @running)
          transcript.finish(yield(transcript))
          0
        rescue Mistakes
          raise
        rescue Fail => e
          transcript.failed(e)
          1
        end

        def read(path)
          File.read(path, encoding: "UTF-8").strip
        rescue SystemCallError => e
          raise Refuse, "cannot read the secret in #{path}: #{e.message[/\A[^@]+/].strip}"
        end

        def event
          run = {"run" => Kit::Example::RUN} if Domain::Event::OF_A_RUN.include?(@type)
          Domain::Event.new(id: @id || SecureRandom.uuid_v7, type: @type, subject: @service["id"], at: @time || Time.now,
            data: {"title" => @service["title"], **run, **@data, "text" => @text})
        end

        # The service that is checked, at an address that the developer wrote.
        def door
          # Only a plugin that reads from the service needs the address, and it says so by asking.
          unless @url
            return ->(_path) {
              @address_missed = true
              raise Fail, NO_ADDRESS
            }
          end
          base = @url.chomp("/")
          ->(path) {
            begin
              @desk.wire.call("GET", URI.parse("#{base}#{path}"), {}, nil, home: true, seconds: 15)
            rescue Gate::Trouble => e
              raise Fail, e.message
            end
          }
        end
      end
    end
  end
end
