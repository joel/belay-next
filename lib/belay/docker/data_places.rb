# frozen_string_literal: true

module Belay
  module Docker
    # The data of a service: some folders and volumes. Root in a helper container reads and writes them, because the files
    # belong to whoever the service runs as.
    class DataPlaces
      # Names, kinds, modes, owners and targets of links, and then the contents. Sockets are not data: no archive holds them.
      FINGERPRINT = <<~SH
        set -o pipefail
        cd /d
        { find . ! -type s -print0 | sort -z | xargs -0 -r stat -c '%N %F %a %u:%g'
          find . -type f -print0 | sort -z | xargs -0 -r sha256sum; } | sha256sum | cut -c1-64
      SH

      # Another disk inside a data folder would be emptied together with it, and it may hold anything.
      ALONE = <<~SH
        inside=$(awk '$5 ~ "^/d/" { print substr($5, 4) }' /proc/self/mountinfo | head -n 1)
        [ -z "$inside" ] || { echo "another disk is mounted in it, at $inside. Belay cannot put such a folder back safely" >&2; exit 9; }
      SH

      attr_reader :places

      def initialize(daemon, places) = (@daemon, @places = daemon, places)

      # Only while nothing writes. Returns what `restore` needs. Everything is on the disk when this returns.
      def save(folder)
        @places.each_with_index.map do |place, index|
          name = "data-#{index}.tar.gz"
          @daemon.help(<<~SH, places: [[place, "/d", "ro"], [folder, "/o", "rw"]])
            tar -czf /o/#{name} -C /d .
            tar -tzf /o/#{name} >/dev/null
            chown #{Process.uid}:#{Process.gid} /o/#{name}
            chmod 600 /o/#{name}
            sync -f /o/#{name}
          SH
          {"place" => place, "file" => name, "fingerprint" => fingerprint(place)}
        end
      end

      # Puts every byte back, proves it, and has it on the disk before anything starts.
      def restore(folder, saved)
        if @places != saved.map { it["place"] }
          raise Fail, "the backup holds other data folders than belay.yml lists now"
        end
        saved.each do |one|
          @daemon.help(ALONE + <<~SH, places: [[one["place"], "/d", "rw"], [folder, "/o", "ro"]])
            tar -tzf /o/#{one["file"]} >/dev/null
            find /d -mindepth 1 -maxdepth 1 -exec rm -rf {} +
            tar -xzf /o/#{one["file"]} -C /d
            sync -f /d
          SH
          raise Fail, "the data put back in #{one["place"]} differs from the backup" if fingerprint(one["place"]) != one["fingerprint"]
        end
      end

      def same?(saved) = saved.all? { fingerprint(it["place"]) == it["fingerprint"] }

      def copy_to(others)
        @places.zip(others) do |from, to|
          @daemon.help("cp -a /s/. /d/; chown $(stat -c %u:%g /s) /d; chmod $(stat -c %a /s) /d", places: [[from, "/s", "ro"], [to, "/d", "rw"]])
        end
      end

      # In bytes. Every job asks for it first, so it is also where an unsuitable folder is noticed before anything stops.
      def size
        @places.sum do |place|
          @daemon.help("#{ALONE}du -sk /d | cut -f1", places: [[place, "/d", "ro"]]).to_i * 1024
        rescue Fail => e
          raise Refuse, "the data folder #{place} cannot be backed up: #{e.message[/another disk.*/m] || e.message}"
        end
      end

      # What a bad update could do. Only ever used on the data of a copy, for the fire drill.
      def spoil
        @places.each do |place|
          @daemon.help(<<~SH, places: [[place, "/d", "rw"]])
            echo spoiled > /d/belay-was-here
            file=$(find /d -type f ! -name belay-was-here -size +0 | head -n 1)
            [ -z "$file" ] || echo spoiled > "$file"
          SH
        end
      end

      private

      def fingerprint(place) = @daemon.help(FINGERPRINT, places: [[place, "/d", "ro"]]).strip
    end
  end
end
