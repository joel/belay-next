# frozen_string_literal: true

require "rspec/core/rake_task"
require "standard/rake"

RSpec::Core::RakeTask.new(:spec) { |task| task.rspec_opts = "--tag ~docker" }

namespace :spec do
  desc "The acceptance suite: real updates that fail in many ways, against a real Docker"
  RSpec::Core::RakeTask.new(:docker) { |task| task.rspec_opts = "--tag docker --format documentation" }
end

desc "Draw docs/diagrams/*.yml as SVG"
task :diagrams do
  require_relative "site/load"
  Dir["docs/diagrams/*.yml"].each { File.write(it.sub(/yml\z/, "svg"), Sketch.draw(File.basename(it, ".yml"), File.read(it))) }
end

task default: %i[standard spec]
