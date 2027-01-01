# frozen_string_literal: true

require "digest"

module Belay
  module Domain
    # What comes next for a service, and when. `blocked` says why it does not go in by itself; nil means it will.
    #
    #   :watch    Belay only shows its versions
    #   :new      it has not passed its fire drill yet
    #   :changed  it is set up differently than at its fire drill, so it needs a new one
    #   :held     this release failed, or the owner went back from it
    #   :paused   the owner paused it, or everything
    #   :asks     a major version, and there is no reader, or the owner wants to be asked, or a version in between failed or was skipped
    #   :unread   a major version whose notes the reader has not read yet, or could not read
    #   :review   the reader advises against it, or proposes steps the owner did not allow beforehand
    #   :manual   the owner presses the button for this one
    Plan = Data.define(:release, :newest, :major, :blocked, :because, :opinion, :ready_at, :slot, :between, :later) do
      def blocked? = !blocked.nil?

      def id = release.id

      def steps = opinion&.steps || []

      # Stands for exactly these images and these steps. Whoever presses the button sends it back, so that nobody can approve
      # something that changed after the page was drawn.
      def approval = Digest::SHA256.hexdigest([release.tag, release.digests.sort, steps.map { it.to_h.sort }].inspect)[0, 12]
    end
  end
end
