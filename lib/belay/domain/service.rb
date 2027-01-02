# frozen_string_literal: true

module Belay
  module Domain
    # A service as the owner describes it in belay.yml. Settings builds it; nothing else knows about YAML.
    Service = Data.define(
      :id, :title, :about, :group, :link, :why, # how it looks in the page
      :mode, :wait, :hurry, :majors, :major_parts, :keep, # what may happen, and when
      :folder, :file, :updates, :companions, :data, :ignore, # the compose project: what carries the version, and what it writes
      :check, :counts, :commands, :may_change, :ready_seconds, :stable_seconds, # how Belay knows that it works
      :image, :tags, :github, :versions, :running, # where versions come from; running is a Probe
      :warnings # {plugin => settings, or nil when the owner does not want to hear from it}
    ) do
      def initialize(id:, mode: :manual, title: id, about: nil, group: nil, link: nil, why: nil, wait: 3 * 86_400, hurry: :never, majors: :auto,
        major_parts: nil, keep: 3, folder: nil, file: nil, updates: [], companions: [], data: [], ignore: [], check: Check.new,
        counts: [], commands: {}, may_change: [], ready_seconds: 600, stable_seconds: 60, image: nil, tags: TagPattern.new,
        github: nil, versions: {}, running: nil, warnings: {})
        super
      end

      def auto? = mode == :auto
      def manual? = mode == :manual
      def watch? = mode == :watch

      # Whether a version that closes a critical hole may wait for one day only (ADR-0019).
      def hurries? = hurry == :critical

      # Every plugin that the owner named for this service, with the settings for it: {name => settings}
      def plugins = questions.each_with_object({}) { |(_, name, settings), all| all[name] = {**all.fetch(name, {}), **settings} }

      # The same one by one: [[question, name, settings]]
      def questions
        {"versions" => versions, "check" => check.plugins, "running" => running&.plugin, "warnings" => warnings.compact}.flat_map { |question, asked| (asked || {}).map { |name, settings| [question, name, settings] } }
      end

      # Every Compose service that stops and starts during an update.
      def members = companions + updates

      # Steps the owner agreed to beforehand: the commands and the variables that belay.yml names. A new value is never among
      # them, because belay.yml can allow a name but cannot know which value a stranger will propose.
      def allows?(step)
        return false unless updates.include?(step.service)
        case step.kind
        in :run then commands.key?(step.command)
        in :rename_env | :remove_env then step.variables.all? { may_change.include?(it) }
        in :set_env then false
        end
      end
    end
  end
end
