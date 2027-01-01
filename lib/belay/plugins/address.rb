# frozen_string_literal: true

require "ipaddr"

module Belay
  module Plugins
    # Which kind of place an IP address is:
    #   :public  the internet
    #   :home    this server and private networks; only when the owner wrote the address
    #   :never   such as link-local, where the cloud keeps its keys; only when the owner wrote exactly this number
    module Address
      NETWORKS = ->(list) { list.map { IPAddr.new(it) }.freeze }
      # Also shared addresses (100.64), which VPNs use, and the ones for examples in documentation.
      HOME = NETWORKS.call(%w[127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10 198.18.0.0/15
        192.0.2.0/24 198.51.100.0/24 203.0.113.0/24 ::1/128 fc00::/7 2001:db8::/32])
      NEVER = NETWORKS.call(%w[0.0.0.0/8 169.254.0.0/16 192.0.0.0/24 224.0.0.0/4 240.0.0.0/4 2001::/32 2002::/16])
      PUBLIC_V6 = IPAddr.new("2000::/3")
      # Networks without IPv4 wrap its addresses like this, so the one inside counts.
      WRAPPED = IPAddr.new("64:ff9b::/96")

      module_function

      def kind(text)
        address = IPAddr.new(text.to_s.sub(/%.*/, "")).native
        address = IPAddr.new(address.to_i & 0xffffffff, Socket::AF_INET) if address.ipv6? && WRAPPED.include?(address)
        return :home if HOME.any? { it.family == address.family && it.include?(address) }
        return :never if NEVER.any? { it.family == address.family && it.include?(address) }
        return :never if address.ipv6? && !PUBLIC_V6.include?(address)
        :public
      end
    end
  end
end
