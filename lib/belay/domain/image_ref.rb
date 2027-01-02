# frozen_string_literal: true

module Belay
  module Domain
    # The name of an image: repository, and a tag, a digest, or both.
    ImageRef = Data.define(:repository, :tag, :digest) do
      def self.parse(text)
        name, _, digest = text.to_s.partition("@")
        folder, slash, last = name.rpartition("/")
        last, _, tag = last.partition(":")
        new(repository: "#{folder}#{slash}#{last}", tag: tag.empty? ? nil : tag, digest: digest.empty? ? nil : digest)
      end

      def initialize(repository:, tag: nil, digest: nil) = super

      # Docker writes the same image with and without this prefix.
      def same_repository?(other) = short(repository) == short(other.repository)

      # With the registry and the folder that Docker leaves out, so that everybody names an image the same way.
      def full_name
        registry = repository[%r{\A(?:localhost|[^/]*[.:][^/]*)(?=/)}]
        return repository if registry && registry != "docker.io"
        name = short(repository)
        "docker.io/#{"library/" unless name.include?("/")}#{name}"
      end

      def to_s = [repository, tag && ":#{tag}", digest && "@#{digest}"].join

      private

      def short(name) = name.delete_prefix("docker.io/").delete_prefix("library/")
    end
  end
end
