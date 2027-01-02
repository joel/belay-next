# frozen_string_literal: true

module Belay
  module Plugins
    # What a plugin says about itself in plugin.yml: who it is, which questions it answers, and what it may touch. Belay
    # reads it without running anything.
    Manifest = Data.define(:contract, :name, :version, :title, :about, :homepage, :licence, :image, :run, :answers, :events,
      :settings, :hosts, :secrets, :private) do
      def initialize(private: false, **) = super

      def self.read(folder)
        path = File.join(folder, Manifest::FILE)
        raise Refuse, "there is no #{Manifest::FILE} in #{folder}. A plugin is a folder with that file and a program" unless File.file?(path)
        raise Refuse, "#{Manifest::FILE} is larger than #{Manifest::SIZE / 1024} KB" if File.size(path) > Manifest::SIZE
        parse(File.read(path, encoding: "UTF-8"))
      end

      # Raises Mistakes with everything that is wrong.
      def self.parse(text) = ManifestReader.new(text).manifest

      # Stands for a manifest that this Belay cannot read any more.
      def self.outdated(name)
        new(contract: nil, name:, version: "0.0.0", title: name, about: "It was written for another Belay. Add it again.", homepage: nil, licence: nil,
          image: Manifest::BELAY, run: [], answers: [], events: [], settings: {}, hosts: [], secrets: {})
      end

      # Whether it was written for this version of the contract, or for a later one.
      def since?(version) = (contract.split(".").map(&:to_i) <=> version.split(".").map(&:to_i)) >= 0

      def answers?(ask) = answers.include?(ask)

      # The image of the Belay that runs, with Ruby, sh and jq. Any other image belongs to somebody else.
      def own_image? = image != Manifest::BELAY

      # Pinned to exact content, so that nobody can replace it later.
      def pinned? = !own_image? || image.match?(/(?:\A|@)sha256:\h{64}\z/)

      # What the service itself says for the settings with "from".
      def found_in(service) = settings.transform_values { it.found_in(service) }.compact

      # The settings as the plugin gets them for a question, or Mistakes with everything that is wrong or missing.
      def values(given, question)
        wrong = (given.keys - settings.keys).map { "it has no setting called #{it}#{Mistakes.hint(it, settings.keys)}" }
        values = settings.select { |_, setting| setting.for?(question) }.filter_map do |name, setting|
          value = given[name].nil? ? setting.default : given[name]
          next [name, setting.read(value, whole: since?(Manifest::WHOLE))] unless value.nil?
          wrong << "#{name} is missing (#{setting.about})" if setting.required?
        rescue ArgumentError => e
          wrong << "#{name} #{e.message}"
          nil
        end
        raise Mistakes.new("the settings for the plugin #{name}", wrong) if wrong.any?
        values.grep(Array).to_h
      end
    end

    Manifest::FILE = "plugin.yml"
    Manifest::WHOLE = "0.10" # from here on, an address with a path arrives as it was written
    Manifest::SIZE = 64 * 1024
    Manifest::BELAY = "belay"
  end
end
