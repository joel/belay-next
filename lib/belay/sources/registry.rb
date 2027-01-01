# frozen_string_literal: true

require "digest"
require "time"

module Belay
  module Sources
    # Asks container registries which tags an image has, and which exact image is behind a tag. It only reads, and it speaks
    # the one language that all registries share: https://github.com/opencontainers/distribution-spec
    class Registry
      # An index lists one image per platform. Its digest is the one that Docker remembers for a pulled image.
      FORMATS = %w[
        application/vnd.oci.image.index.v1+json
        application/vnd.docker.distribution.manifest.list.v2+json
        application/vnd.oci.image.manifest.v1+json
        application/vnd.docker.distribution.manifest.v2+json
      ].join(", ").freeze
      PAGES = 200
      TAG = /\A\w[\w.-]{0,127}\z/
      DIGEST = /\Asha256:\h{64}\z/
      # Docker is from 2013. Images that can be built again bit by bit say 1970 instead of the truth.
      FIRST_IMAGE = Time.utc(2013)
      CPUS = {"x86_64" => "amd64", "x64" => "amd64", "aarch64" => "arm64", "armv7l" => "arm", "i686" => "386", "powerpc64le" => "ppc64le"}.freeze

      def self.cpu = CPUS.fetch(RbConfig::CONFIG["host_cpu"], RbConfig::CONFIG["host_cpu"])

      # plain: registries that may be asked without encryption, such as "192.0.2.10:5000". This server always may.
      def initialize(http: HTTP.new, logins: DockerLogin.new, plain: [], cpu: self.class.cpu)
        @http, @plain, @cpu = http, plain, cpu
        @passes = Passes.new(http:, logins:)
      end

      # Every tag, in the order of the registry. Half a list would look as if nothing newer existed, so it is all or Fail.
      def tags(repository)
        address = address(repository)
        found, page = [], "#{address.base}/v2/#{address.name}/tags/list?n=1000"
        PAGES.times do
          answer = Refusals.check(ask(address, :get, page), address)
          found.concat(Array(answer.json["tags"]).grep(TAG))
          following = next_page(answer, page) or return found.uniq
          raise Fail, "#{address.title} wants to go on at another server" unless following.start_with?("#{address.base}/")
          page = following
        end
        raise Fail, "#{address} has more tags than Belay can look through"
      end

      # The digest of the image that a tag means right now. Nil when there is no such tag.
      #
      # Only the head is asked for: on Docker Hub, that does not count as a download.
      def digest(repository, tag)
        address = address(repository)
        answer = ask(address, :head, manifest(address, tag), FORMATS)
        return if answer.status == 404
        digest = Refusals.check(answer, address)["docker-content-digest"].to_s
        return digest if DIGEST.match?(digest)
        # The header is a custom, not a duty. The digest is the fingerprint of the text, so it can be computed.
        body = Refusals.check(ask(address, :get, manifest(address, tag), FORMATS), address).body
        "sha256:#{Digest::SHA256.hexdigest(body)}"
      end

      # When the image for this kind of server was built, or nil when it does not say so believably. On Docker Hub this
      # counts as a download, so it is not for every look.
      def created_at(repository, tag)
        address = address(repository)
        image = details(address, manifest(address, tag), FORMATS)
        if image["manifests"]
          mine = choose(image["manifests"]) or return
          image = details(address, manifest(address, mine["digest"]), FORMATS)
        end
        config = image.dig("config", "digest") or return
        date = Time.iso8601(details(address, "#{address.base}/v2/#{address.name}/blobs/#{config}")["created"].to_s)
        date if date >= FIRST_IMAGE
      rescue ArgumentError
        nil # not a date
      end

      private

      def address(repository) = Address.of(repository, plain: @plain)

      def manifest(address, reference) = "#{address.base}/v2/#{address.name}/manifests/#{reference}"

      def details(address, url, accept = nil)
        found = Refusals.check(ask(address, :get, url, accept), address).json
        found.is_a?(Hash) ? found : {}
      end

      def ask(address, verb, url, accept = nil)
        put = -> { @http.public_send(verb, url, {"Accept" => accept}.compact.merge(@passes.for(address))) }
        answer = put.call
        (answer.status == 401 && @passes.renew(address, answer["www-authenticate"])) ? put.call : answer
      end

      def next_page(answer, page)
        link = answer["link"].to_s[/<([^>]+)>\s*;\s*rel="?next/, 1] or return
        following = URI.join(page, link).to_s
        raise Fail, "#{answer.host} repeats the same list of tags without end" if following == page
        following
      rescue URI::Error
        raise Fail, "#{answer.host} sent something that Belay does not understand"
      end

      # Notes about the build are listed as images for an unknown platform.
      def choose(images)
        real = images.select { it.dig("platform", "os") == "linux" }
        real.find { it.dig("platform", "architecture") == @cpu } || real.first
      end
    end
  end
end
