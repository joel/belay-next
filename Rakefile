# frozen_string_literal: true

require "rspec/core/rake_task"
require "standard/rake"

RSpec::Core::RakeTask.new(:spec) { |task| task.rspec_opts = "--tag ~docker" }

namespace :spec do
  desc "Everything that needs a real Docker: the parts of the engine, and then updates that fail in many ways"
  task :docker do
    sh "bundle exec rspec --tag docker spec/docker spec/plugins"
    sh "spec/acceptance/run"
  end
end

desc "Draw docs/diagrams/*.yml as SVG"
task :diagrams do
  require_relative "site/load"
  Dir["docs/diagrams/*.yml"].each { File.write(it.sub(/yml\z/, "svg"), Sketch.draw(File.basename(it, ".yml"), File.read(it))) }
end

namespace :site do
  desc "Build the documentation website in site/build"
  task :build do
    require_relative "site/load"
    pages = Site::Build.new(root: __dir__, out: File.join(__dir__, "site/build")).call
    puts "#{pages} pages in site/build"
  rescue Site::Mistakes, Sketch::Mistake => e
    abort e.message
  end

  desc "Show the website on http://127.0.0.1:4000, and build it again after a change"
  task :serve do
    require_relative "site/load"
    Site::Preview.start(root: __dir__, port: Integer(ENV.fetch("PORT", "4000")))
  end

  desc "Take the pictures in docs/images again, from the demo. Needs Node and Google Chrome"
  task :pictures do
    require_relative "site/load"
    Site::Camera.new(out: "docs/images").take
  end
end

namespace :plugins do
  desc "Check that share/registry is whole, signed, and fresh enough for a release"
  task :check do
    require_relative "lib/belay"
    list = Belay::Plugins::Registries::TravellingCopy.new(from: Belay::Plugins::Registries::Public::COPY).check_for_release
    puts "share/registry holds list #{list.serial}, signed on #{list.made.strftime("%Y-%m-%d")}, and every file fits it"
  rescue Belay::Fail => e
    abort e.message
  end

  desc "Take a copy of the published public registry into share/registry, which travels with each release: FROM=folder"
  task :copy do
    require_relative "lib/belay"
    from = ENV["FROM"] or abort "Say where it is: rake plugins:copy FROM=folder. The folder holds index.json and plugins/"
    list = Belay::Plugins::Registries::TravellingCopy.new(from:).call
    puts "#{list.plugins.size} plugins travel in share/registry now, as list #{list.serial}"
  rescue Belay::Fail => e
    abort e.message
  end
end

desc "Make the website of an invented registry in site/showroom, to look at it. TO=folder puts it elsewhere"
task :showroom do
  require_relative "lib/belay"
  require_relative "spec/support/showroom"
  to = ENV.fetch("TO", File.join(__dir__, "site/showroom"))
  said = Belay::Plugins::Registries::Site::Build.new(Showroom.list, to:).call
  puts said, "The website is in #{to}"
end

task default: %i[standard spec]
