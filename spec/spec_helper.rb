# frozen_string_literal: true

require "belay"
Dir[File.join(__dir__, "support/**/*.rb")].each { require it }

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed
  config.expect_with(:rspec) { it.max_formatted_output_length = 1000 }
  config.filter_run_when_matching :focus
end
