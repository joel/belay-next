# frozen_string_literal: true

require "fileutils"

module Belay
  module Plugins
    class Registries
      # The public registry as it travels with a release, so that a server without internet finds the plugins too (ADR-0018).
      # Everything is checked before the first file is replaced: nobody looks at it again until it is on all servers.
      class TravellingCopy
        DAYS = 30 # a release goes out with a copy that is not older than this

        # from: a folder with index.json and plugins/, such as what the registry has published
        def initialize(from:, to: Public::COPY, keys: Public::KEYS) = (@from, @to, @keys = Carriers::Folder.new(from), to, keys)

        # Returns the List that travels now.
        def call
          raise Refuse, "there is no real key of the public registry in #{File.basename(__dir__)}/public.rb yet, so nobody could believe a copy" if @keys.none? { Key.public(it) }
          text = @from.index
          list = read(text)
          raise Refuse, "its list is older than the one that travels already" if (before = last) && before.serial > list.serial
          archives = archives(list)
          write(text, archives)
          list
        end

        # Raises when something of the copy that is there is missing or damaged.
        def check
          carrier = Carriers::Folder.new(@to)
          read(carrier.index).tap { archives(it, carrier) }
        end

        # What a release asks: the copy is whole, and it was signed lately.
        def check_for_release(now: Time.now)
          list = check
          return list if list.made && now - list.made <= DAYS * DAY
          raise Refuse, "the copy that travels was signed #{list.made ? "on #{list.made.strftime("%Y-%m-%d")}" : "at no known time"}, and a release takes one from the last #{DAYS} days. Take a fresh one: rake plugins:copy FROM=folder"
        end

        private

        def read(text) = List.parse(Envelope.open(text, @keys).list).tap { |list| raise Mistakes.new("this list is not good enough to travel", list.odd) if list.odd.any? }

        # Nil when nothing good is there.
        def last
          read(Carriers::Folder.new(@to).index)
        rescue Fail
          nil
        end

        # {path => bytes} of all versions that Belay could add
        def archives(list, carrier = @from)
          list.plugins.flat_map { |plugin| plugin.versions.map { |release| ["plugins/#{plugin.name}/#{release.version}.tar.gz", release.verified(carrier.archive(plugin.name, release.version))] } }.to_h
        rescue Refuse => e
          raise Refuse, "the copy is not whole: #{e.message}"
        end

        def write(text, archives)
          FileUtils.rm_rf(File.join(@to, "plugins"))
          archives.each do |path, bytes|
            FileUtils.mkdir_p(File.dirname(File.join(@to, path)))
            File.binwrite(File.join(@to, path), bytes)
          end
          File.binwrite(File.join(@to, Envelope::FILE), text)
        end
      end
    end
  end
end
