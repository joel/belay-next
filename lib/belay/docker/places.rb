# frozen_string_literal: true

module Belay
  module Docker
    # Comparing places where data lives: folders of the server, and names of volumes.
    module Places
      module_function

      # The place is one of the roots, or inside one.
      def covered?(place, roots)
        return false if place.nil?
        roots.any? { place == it || (it.start_with?("/") && place.start_with?("#{it.chomp("/")}/")) }
      end

      # One is the other, or inside the other, also by way of a symbolic link.
      def overlap?(place, roots)
        return roots.include?(place) unless place&.start_with?("/")
        here = real(place)
        roots.select { it.start_with?("/") }.any? { covered?(here, [real(it)]) || covered?(real(it), [here]) }
      end

      def real(place)
        place&.start_with?("/") ? File.realpath(place) : place
      rescue SystemCallError
        place
      end

      # A socket reaches a living process, even through a mount that is read only.
      def socket_in?(place, depth = 2)
        return true if File.socket?(place)
        depth.positive? && File.directory?(place) &&
          Dir.each_child(place).first(2000).map { File.join(place, it) }.reject { File.symlink?(it) }.any? { socket_in?(it, depth - 1) }
      rescue SystemCallError
        false
      end
    end
  end
end
