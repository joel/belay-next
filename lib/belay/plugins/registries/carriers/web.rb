# frozen_string_literal: true

require "uri"

module Belay
  module Plugins
    class Registries
      module Carriers
        # A registry behind a web server. The owner wrote the address, so it may be one at home, and it gets the login. Another
        # server that it sends us on to gets neither the login nor the way into the house.
        class Web
          SECONDS = 60 # the page waits for 90
          HOPS = 5
          REDIRECTS = [301, 302, 303, 307, 308].freeze

          # login: returns the value of the header Authorization, and is asked anew each time; nil when there is none
          def initialize(url, login:, wire:)
            @base, @login, @wire = URI(url.end_with?("/") ? url : "#{url}/"), login, wire
          end

          def index = get(Envelope::FILE, Envelope::SIZE)

          def archive(name, version) = get("plugins/#{name}/#{version}.tar.gz", Archive::SIZE)

          private

          def get(path, most)
            uri, ends = @base + path, Process.clock_gettime(Process::CLOCK_MONOTONIC) + SECONDS
            (HOPS + 1).times do
              left = ends - Process.clock_gettime(Process::CLOCK_MONOTONIC)
              raise Fail, "#{@base.host} did not answer in time" unless left.positive?
              answer = @wire.call("GET", uri, headers(uri), nil, home: own?(uri), seconds: left, most:)
              return answer[:body] if answer[:status] == 200
              raise Fail, trouble(uri, path, answer[:status]) unless REDIRECTS.include?(answer[:status]) && answer[:headers]["location"]
              uri = follow(uri, answer[:headers]["location"])
            end
            raise Fail, "#{@base.host} sends Belay round in circles"
          rescue Gate::Trouble => e
            raise Fail, e.message
          end

          def headers(uri) = (@login && own?(uri)) ? {"Authorization" => @login.call} : {}

          # Scheme, name and port. The same name on another port can be somebody else.
          def own?(uri) = Gate::Origin.of(uri) == Gate::Origin.of(@base)

          def follow(uri, target)
            address = uri + target
            return address if address.is_a?(URI::HTTP) && !address.hostname.to_s.empty? && !address.userinfo
            raise URI::InvalidURIError
          rescue URI::Error
            raise Fail, "#{uri.host} sends Belay on to something that is no web address"
          end

          def trouble(uri, path, status)
            case status
            when 401, 403 then "#{uri.host} does not let Belay in (#{status}). #{@login ? "Look at the file that login names" : "It may need a login"}"
            when 404 then "#{uri.host} has no #{path} there"
            else "#{uri.host} answered #{status} for #{path}"
            end
          end
        end
      end
    end
  end
end
