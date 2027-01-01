# frozen_string_literal: true

module Belay
  module Domain
    # What comes next for a service, and when. `blocked` says why it does not go in by itself; nil means it will.
    #
    #   :watch    Belay only shows its versions
    #   :new      it has not passed its fire drill yet
    #   :paused   the owner paused it, or everything
    #   :held     this release failed, or the owner went back from it
    #   :asks     a major version, and nobody read its notes
    #   :review   the reader advises against it, or proposes steps the owner did not allow beforehand
    #   :manual   the owner presses the button for this one
    Plan = Data.define(:release, :newest, :major, :blocked, :opinion, :ready_at, :slot, :between, :later) do
      def blocked? = !blocked.nil?
      def id = release.id
    end
  end
end
