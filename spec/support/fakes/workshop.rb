# frozen_string_literal: true

module Fakes
  # Hands out one stack for everything, and remembers which images may go.
  class Workshop
    attr_accessor :stack, :copy
    attr_reader :forgotten, :swept

    def sweep = @swept = true
    def rescue(_story) = @stack
    def glance(_service) = @stack
    def live(_service) = @stack
    def candidate(service) = live(service)
    def rehearse(_live, log:) = yield @copy
    def copies = "/copies"
    def disk(folder) = Disk.new(name: folder, free: 10 * 1024**4)

    Disk = Data.define(:name, :free)
    def images = self
    def keep(_image, as:) = nil
    def forget(service, needed:) = @forgotten = [service, needed.sort]
  end
end
