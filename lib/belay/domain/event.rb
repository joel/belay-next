# frozen_string_literal: true

module Belay
  module Domain
    # A fact: something that has already happened and was stored together with its consequences. Nobody can veto an event,
    # and whoever reacts to one can fail without harm.
    Event = Data.define(:seq, :id, :type, :subject, :at, :data) do
      def initialize(type:, at:, subject: nil, data: {}, id: nil, seq: nil)
        raise ArgumentError, "unknown event #{type}" unless Event::TYPES.key?(type)
        super(seq:, id:, type:, subject:, at:, data: data.transform_keys(&:to_s).freeze)
      end

      # How an event looks outside of Belay, after https://cloudevents.io.
      def envelope
        {"specversion" => "1.0", "id" => id, "source" => "belay", "type" => "belay.#{type}", "subject" => subject,
         "time" => at.iso8601, "datacontenttype" => "application/json", "data" => data}.compact
      end

      # The finished sentence for a message.
      def text = data["text"]
    end

    # The types that tell of a run, and so hold its number in data "run".
    Event::OF_A_RUN = %w[update.started update.installed update.refused update.caught updates.halted service.adopted service.not_adopted service.went_back service.stayed drill.passed drill.failed].freeze

    # The catalogue. The documentation, the plugin contract and the tests are all made from this list.
    Event::TYPES = {
      "version.found" => "Belay saw a release for the first time",
      "update.waiting" => "a release needs a decision of the owner",
      "update.skipped" => "the owner skipped a version",
      "update.started" => "an update began",
      "update.installed" => "the new version runs and passed every check",
      "update.refused" => "the update did not happen, and the service runs as before",
      "update.caught" => "the new version failed, and the old one is back with its data",
      "service.adopted" => "the fire drill passed, and Belay looks after the service from now on",
      "service.not_adopted" => "the adoption was undone, and the service runs as before",
      "service.went_back" => "the owner went back to the version before",
      "service.stayed" => "going back to the version before failed, and the service stays on the one it had",
      "drill.passed" => "a fire drill on a copy brought everything back",
      "drill.failed" => "a fire drill did not bring everything back; the service will not be updated",
      "warning.found" => "a warning is about the version that runs: a security hole, or a last day that is close or over",
      "look.failing" => "Belay could not find out the versions of a service for a whole day",
      "updates.halted" => "going back failed, so all updates are stopped until the owner looks at it",
      "updates.resumed" => "the owner repaired the service, and its check agrees",
      "plugin.newer" => "the registry of an installed plugin has a newer version of it",
      "plugin.stopped" => "the registry of an installed plugin took this version out of use; one that does harm is not started any more"
    }.freeze
  end
end
