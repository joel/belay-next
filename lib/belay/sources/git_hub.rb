# frozen_string_literal: true

require "time"

module Belay
  module Sources
    # The release notes of a project on GitHub.
    #
    # Without a token GitHub answers 60 questions an hour for the whole house, and "nothing has changed" counts as an
    # answer too. So its answers are kept for some hours, and when it says no, nobody asks again before the time it names.
    class GitHub
      FRESH = 5 * 60 * 60 # seconds
      FRESH_WITHOUT_NEWEST = 12 * 60 # the image is often there some minutes before its notes
      PAGES = 5 # of 100 releases
      LONGEST = 40_000 # characters per release
      # "v2.9.1", "app-2.9.1", "app@2.9.1", and "2.9.1-ls261" for the 261st build of the same version
      IN_A_TAG = /(?:\A|[^\d.])v?(\d+(?:\.\d+){1,3})(?:-(?:ls|r)?\d{1,4})?\z/

      # memory: anything with [] and []= that keeps plain values, such as storage.facts
      def initialize(http: HTTP.new, memory: {}, clock: Time, token_file: nil, api: "https://api.github.com")
        @http, @memory, @clock, @token_file, @api = http, memory, clock, token_file, api
      end

      # => {version text => Domain::Note}. When GitHub does not answer, the last answer counts, however old it is, and the
      # block gets a sentence about that. Fail when there is none.
      #
      # running: how far back to read · newest: the version whose notes are wanted most
      def of(service, running: nil, newest: nil)
        return {} unless service.github
        key = "github:#{service.github}"
        kept = @memory[key]
        begin
          kept = @memory[key] = fetch(service, running, kept) unless kept && good?(kept, service, running, newest)
        rescue Fail => e
          raise unless kept
          yield "the release notes are from #{Time.iso8601(kept["at"]).getlocal.strftime("%Y-%m-%d %H:%M")}: #{e.message}" if block_given?
        end
        notes(kept, service)
      end

      private

      def good?(kept, service, running, newest)
        complete = newest.nil? || versions(kept, service).include?(Domain::Version[newest])
        reaches?(kept, service, running) && @clock.now - Time.iso8601(kept["at"]) < (complete ? FRESH : FRESH_WITHOUT_NEWEST)
      end

      # Two services can share a project and run different versions of it, so the answer for one may be too short for the other.
      def reaches?(kept, service, running)
        kept["whole"] || running.nil? || versions(kept, service).include?(Domain::Version[running])
      end

      def fetch(service, running, kept)
        found, etag, whole = [], nil, false
        (1..PAGES).each do |number|
          known = kept["etag"] if kept && number == 1 && reaches?(kept, service, running)
          answer = ask("/repos/#{service.github}/releases?per_page=100&page=#{number}", service, known)
          return kept.merge("at" => @clock.now.iso8601) if answer.status == 304
          page = answer.json
          raise Fail, "GitHub sent something that Belay does not understand" unless page.is_a?(Array)
          etag ||= answer["etag"]
          found.concat(page.reject { it["draft"] || it["prerelease"] }.map { plain(it) })
          whole = page.size < 100 || number == PAGES # further back than this, nobody looks
          break if whole || (running && reaches?({"releases" => found}, service, running))
        end
        {"at" => @clock.now.iso8601, "etag" => etag, "whole" => whole, "releases" => found}
      end

      def plain(release)
        {"tag" => release["tag_name"].to_s, "url" => release["html_url"], "text" => release["body"].to_s[0, LONGEST], "date" => release["published_at"]}
      end

      def ask(path, service, etag)
        raise Fail, limit if @closed_until && @clock.now < @closed_until
        headers = {"Accept" => "application/vnd.github+json", "X-GitHub-Api-Version" => "2022-11-28"}
        headers["Authorization"] = "Bearer #{token}" if token
        headers["If-None-Match"] = etag if etag
        answer = @http.get("#{@api}#{path}", headers)
        return answer if answer.ok? || answer.status == 304
        raise Fail, refusal(answer, service)
      end

      def refusal(answer, service)
        case answer.status
        when 401 then "GitHub does not accept the token in #{@token_file}"
        when 404 then "GitHub has no project #{service.github}"
        when 403, 429
          return "GitHub does not show #{service.github} (#{answer.status})" unless answer["retry-after"] || answer["x-ratelimit-remaining"] == "0"
          @closed_until = answer["retry-after"] ? @clock.now + answer["retry-after"].to_i : Time.at(answer["x-ratelimit-reset"].to_i)
          limit
        else "GitHub has a problem of its own (#{answer.status})"
        end
      end

      def limit
        "GitHub answers no more questions until #{@closed_until.getlocal.strftime("%H:%M")}#{". A token in github_token_file raises the limit" unless @token_file}"
      end

      # Read every time, so that a new token counts without a restart.
      def token
        @token_file && File.read(@token_file).strip
      rescue SystemCallError
        raise Fail, "the file with the GitHub token, #{@token_file}, cannot be read"
      end

      def versions(kept, service) = kept["releases"].filter_map { version_in(it["tag"], service) }

      def notes(kept, service)
        kept["releases"].each_with_object({}) do |release, all|
          version = version_in(release["tag"], service) or next
          all[version.text] ||= Domain::Note.new(url: release["url"], text: release["text"], published_at: release["date"] && Time.iso8601(release["date"]))
        end
      end

      # The pattern of a service describes its images. Releases are often named in another way, so the number alone counts
      # too. Only where GitHub itself is the list of versions, the owner's pattern has the last word.
      def version_in(tag, service)
        number = tag[IN_A_TAG, 1]
        service.tags.version_in(tag) || (number && (service.tags.version_in(number) || (Domain::Version[number] if images?(service))))
      end

      def images?(service) = !service.watch? || !service.image.nil?
    end
  end
end
