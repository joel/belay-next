# frozen_string_literal: true

module Belay
  module Domain
    # A service as the owner describes it in belay.yml. Settings::File builds it; nothing else knows about YAML.
    Service = Data.define(
      :id, :title, :about, :group, :link, :why, # how it looks in the page
      :mode, :wait, :majors, :major_parts, :keep, # what may happen, and when
      :folder, :file, :updates, :with, :data, :ignore, # the compose project: what carries the version, and what it writes
      :check, :counts, :commands, :may_change, :ready_seconds, :stable_seconds, # how Belay knows that it works
      :image, :tags, :github, :versions, :running # where versions come from
    ) do
      def initialize(id:, mode: :manual, title: id, about: nil, group: nil, link: nil, why: nil, wait: 3 * 86_400, majors: :auto,
        major_parts: nil, keep: 3, folder: nil, file: nil, updates: [], with: [], data: [], ignore: [], check: Check.new,
        counts: [], commands: {}, may_change: [], ready_seconds: 600, stable_seconds: 60, image: nil, tags: TagPattern.new,
        github: nil, versions: {}, running: nil)
        super
      end

      def auto? = mode == :auto
      def manual? = mode == :manual
      def watch? = mode == :watch

      # Every Compose service that stops and starts during an update.
      def members = with + updates

      # Steps the owner agreed to beforehand: the commands and the variables that belay.yml names.
      def allows?(step)
        return commands.key?(step.command) if step.kind == :run
        updates.include?(step.service) && step.variables.all? { may_change.include?(it) }
      end
    end

    # How Belay knows that a service works. Running is not the same as working.
    Check = Data.define(:url, :host, :status, :contains, :log_fail, :plugins) do
      def initialize(url: nil, host: nil, status: [], contains: nil, log_fail: nil, plugins: {})
        super(url:, host:, status: Array(status), contains:, log_fail: log_fail && Regexp.new(log_fail), plugins:)
      end
    end

    # A number that may never fall across an update, such as the number of rows in a table.
    Count = Data.define(:service, :command, :what)
  end
end
