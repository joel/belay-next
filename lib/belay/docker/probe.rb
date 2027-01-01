# frozen_string_literal: true

require "json"
require "securerandom"
require "uri"

module Belay
  module Docker
    # Asks a service for a page, from a helper container in the right network. So the same check works for a copy that
    # nobody else can reach.
    class Probe
      Answer = Data.define(:status, :headers, :body)
      # What curl says at the end goes to the other pipe, so the body stays exactly what the service sent.
      REPORT = "%{stderr}\nbelay %{http_code} %{header_json}"

      # network: where the helper stands · detour: [[host:port as asked, host:port to go to]]
      def initialize(daemon, check, network:, detour: nil)
        @daemon, @check, @network, @detour = daemon, check, network, detour
      end

      # Raises Fail when the page of belay.yml is not as wanted.
      def answers?
        return true unless @check.url
        answer = get(@check.url, host: @check.host)
        wanted = @check.status.empty? ? answer.status < 400 : @check.status.include?(answer.status)
        raise Fail, "#{@check.url} answered #{answer.status}" unless wanted
        if @check.contains && !answer.body.include?(@check.contains)
          raise Fail, "the answer of #{@check.url} does not contain '#{@check.contains}'"
        end
        true
      end

      def get(url, host: nil)
        words = ["-sSk", "--max-time", "10", "--max-filesize", "5000000", "-w", REPORT]
        words += ["-H", "Host: #{host}"] if host
        words += ["--connect-to", "#{address(url)}:#{@detour.call(url)}"] if @detour
        result = @daemon.try("run", "--rm", "--network", @network, "--name", "belay-helper-#{SecureRandom.hex(4)}", "--label", "#{Daemon::HELPER}=1",
          "--log-driver", "none", "--pull", "never", "--entrypoint", "curl", @daemon.helper, *words, "--", url, timeout: 60)
        raise Fail, "no answer from #{url}: #{Redaction.hide(result.err[/\A.*?(?=^belay \d{3} |\z)/m].strip).then { it[-200..] || it }}" unless result.ok?
        report = result.err.match(/^belay (?<status>\d+) (?<headers>\{.*\})/m) or raise Fail, "no answer from #{url}"
        Answer.new(status: report[:status].to_i, headers: JSON.parse(report[:headers]).transform_values { it.join(", ") }, body: result.out)
      end

      private

      def address(url) = URI(url).then { "#{it.host}:#{it.port}" }
    end
  end
end
