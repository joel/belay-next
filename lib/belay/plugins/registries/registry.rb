# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # One registry that the owner trusts: its name in belay.yml, its list, and the way to its files.
      class Registry
        attr_reader :name

        # travelling: the folder with the copy that came with Belay
        def initialize(name, address, keep:, carrier:, travelling: nil)
          @name, @address, @keep, @carrier, @travelling = name, address, keep, carrier, travelling
        end

        def list = kept&.list

        def title = list&.title || name
        def page? = @address.page
        def private? = name != Public::NAME

        def fetched_at = time("fetched_at")
        def tried_at = time("tried_at")

        # Why the last try to fetch the list failed, or nil.
        def error = facts["error"]

        # The copy that travels is as old as the release, and still good: a server without internet has nothing else.
        def stale?(now) = kept.nil? || (!kept.travelled && kept.list.expired?(now))

        # Returns the list; raises Fail, and remembers why.
        def fetch(now)
          @keep.take(name, @carrier.index, @address.keys, now:, travelling: copy)
        rescue Fail => e
          @keep.failed(name, Redaction.hide(e.message), now:)
          raise
        end

        # The archive of one version, and it is the one that the list means. The copy is asked first.
        def archive(listing, release)
          travelling(listing, release) || check(@carrier.archive(listing.name, release.version), release)
        end

        private

        def kept = @keep.list(name, @address.keys, travelling: copy)
        def facts = @keep.facts(name)
        def time(key) = facts[key]&.then { Time.iso8601(it) }
        def copy = @travelling && File.join(@travelling, Envelope::FILE)

        def travelling(listing, release)
          check(Carriers::Folder.new(@travelling).archive(listing.name, release.version), release) if @travelling
        rescue Fail
          nil # it does not have this one
        end

        def check(bytes, release)
          raise Refuse, "the archive has #{bytes.bytesize} bytes, and the list says #{release.size}" if bytes.bytesize != release.size
          return bytes if "sha256:#{Digest::SHA256.hexdigest(bytes)}" == release.sha256
          raise Refuse, "the archive is not the one in the list: its sha256 differs"
        end
      end
    end
  end
end
