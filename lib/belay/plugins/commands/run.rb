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
          @type, @text, @moment = "update.installed", "This is a test of Belay", "after"
          parser.on("--set NAME=VALUE", "a setting; once for each") { @settings.store(*pair(it)) }
          parser.on("--secret NAME=FILE", "a file that holds a secret; once for each") { @secrets.store(*pair(it)) }
          parser.on("--service ID", "what the service is called") { @service = {"id" => it, "title" => it.capitalize} }
          parser.on("--url ADDRESS", "for a check: where the service answers, such as http://127.0.0.1:3000") { @url = it }
          parser.on("--moment MOMENT", Contract::MOMENTS, "for a check: before or after the update; after if you do not say") { @moment = it }
          parser.on("--event TYPE", Domain::Event::TYPES.keys, "for an event: what happened; update.installed if you do not say") { @type = it }
          parser.on("--text SENTENCE", "for an event: the sentence") { @text = it }
        end

        def work(plugin, question)
          manifest, folder, given = find(plugin)
          return replay(manifest, folder, Kit::Example.read(example(folder, question))) if question.end_with?(".yml")
          raise OptionParser::InvalidArgument, "#{question}; the questions are #{Contract::QUESTIONS.join(", ")}" unless Contract::QUESTIONS.include?(question)
          raise Refuse, "a check needs the address of the service, such as --url http://127.0.0.1:3000" if question == "check" && !@url
          secrets = (given&.secrets || {}).transform_values { @desk.reveal.call(it) }.merge(@secrets.transform_values { read(it) })
          about = (question == "event") ? {event:} : {service: Domain::Service.new(**@service.transform_keys(&:to_sym))}
          show(manifest) do |watcher|
            Talk.new(manifest, folder, sandbox: @desk.sandbox, wire: @desk.wire, settings: (given&.settings || {}).merge(@settings), secrets:, watcher:)
              .ask(question, door:, moment: @moment, **about)
          end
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
          transcript = Kit::Transcript.new(@desk.out, manifest.name)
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

        def event = Domain::Event.new(id: SecureRandom.uuid_v7, type: @type, subject: @service["id"], at: Time.now, data: {"title" => @service["title"], "text" => @text})

        # The service that is checked, at an address that the developer wrote.
        def door
          return unless @url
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
