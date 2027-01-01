# frozen_string_literal: true

module Fakes
  # Stands in for Belay::Sources::Registry.
  #
  #   registry.publish("example/app", "1.0.0", "first build")   # => the digest
  #   registry.down = "does not answer"                         # digests fail from now on; down_for limits it to one tag
  class Registry
    attr_accessor :down, :down_for
    attr_reader :asked

    def self.digest(content) = "sha256:#{Digest::SHA256.hexdigest(content)}"

    def initialize
      @images, @dates, @asked = Hash.new { |all, name| all[name] = {} }, {}, []
    end

    def publish(repository, tag, content = "#{repository}:#{tag}", created_at: nil)
      @dates[[repository, tag]] = created_at
      @images[repository][tag] = self.class.digest(content)
    end

    def withdraw(repository, tag) = @images[repository].delete(tag)

    def tags(repository)
      raise Belay::Fail, "there is no image #{repository}" unless @images.key?(repository)
      @images[repository].keys
    end

    def digest(repository, tag)
      @asked << tag
      raise Belay::Fail, "the registry #{down}" if down && (down_for.nil? || down_for == tag)
      @images[repository][tag]
    end

    def created_at(repository, tag) = @dates[[repository, tag]]
  end
end
