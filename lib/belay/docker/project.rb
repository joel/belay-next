# frozen_string_literal: true

require "digest"
require "json"
require "tempfile"

module Belay
  module Docker
    # A Compose folder: its files, and what Docker Compose makes of them. It is the unit that owns the pins, because several
    # services can share one folder, and so one override file.
    class Project
      FILES = %w[compose.yaml compose.yml docker-compose.yaml docker-compose.yml].freeze
      OVERRIDE = "docker-compose.override.yml"
      # Compose reads one override file. Another one would hide Belay's, or be hidden by it.
      RIVALS = %w[compose.override.yml compose.override.yaml docker-compose.override.yaml].freeze

      attr_reader :folder, :file

      def initialize(folder, daemon:, file: nil)
        @folder, @file, @daemon = File.expand_path(folder), file, daemon
        @main = file || FILES.find { File.file?(path(it)) }
        raise Refuse, "there is no compose file in #{@folder}" unless @main && File.file?(path(@main))
        refuse_rivals unless file
      end

      def path(name) = File.join(@folder, name)

      def name = model["name"]

      def override = Override.new(File.exist?(path(OVERRIDE)) ? File.read(path(OVERRIDE)) : "")

      # secret: it holds values of variables, which can be passwords. Then only the owner and the group may read it.
      def write(override, secret: false)
        override.empty? ? DurableFile.delete(path(OVERRIDE)) : DurableFile.write(path(OVERRIDE), override.text, secret:)
        @model = nil
      end

      # Everything Compose knows about the project, with all variables filled in. A dollar sign in a value is written as $$.
      def model = @model ||= resolve("-f", path(@main), *(["-f", path(OVERRIDE)] if File.exist?(path(OVERRIDE))))

      # Forgets the model, because a person can edit the files at any time.
      def refresh = @model = nil

      # The same, as it would be with another override file. Nothing in the folder changes.
      def model_with(override)
        return resolve("-f", path(@main)) if override.empty?
        Tempfile.create("belay-override") do |file|
          file.write(override.text)
          file.flush
          resolve("-f", path(@main), "-f", file.path)
        end
      end

      # A file with its own name switches off the override that Compose finds by itself, so it has to be named then.
      def compose(*words, **)
        files = @file ? ["-f", path(@main), *(["-f", path(OVERRIDE)] if File.exist?(path(OVERRIDE)))] : []
        @daemon.docker("compose", *files, *words, dir: @folder, **)
      end

      # Tells whether the owner changed the files since. Belay's own pins do not count.
      def fingerprint
        files = [@main, ".env"].map { File.exist?(path(it)) ? File.binread(path(it)) : "" }
        Digest::SHA256.hexdigest(files.map { Digest::SHA256.hexdigest(it) }.join)[0, 12]
      end

      private

      def resolve(*files) = JSON.parse(@daemon.docker("compose", "--project-directory", @folder, *files, "config", "--format", "json", dir: @folder))

      def refuse_rivals
        rival = RIVALS.find { File.exist?(path(it)) }
        raise Refuse, "#{path(rival)} would clash with the file in which Belay pins versions; move it into #{@main}" if rival
        return unless File.file?(path(".env")) && File.read(path(".env")).scrub.match?(/^\s*(export\s+)?COMPOSE_FILE\s*=/)
        raise Refuse, "#{path(".env")} sets COMPOSE_FILE; name the compose file with 'file' in belay.yml instead"
      end
    end
  end
end
