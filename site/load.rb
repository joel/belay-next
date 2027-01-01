# frozen_string_literal: true

require "zeitwerk"
require_relative "../lib/belay" # the identity: the line, the sign and the version

Zeitwerk::Loader.new.tap do |loader|
  loader.push_dir(File.join(__dir__, "lib"))
  loader.setup
end
