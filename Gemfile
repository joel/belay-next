# frozen_string_literal: true

source "https://rubygems.org"

ruby ">= 4.0"

# The engine can use Docker, which is as good as being root. Every gem here is trusted with that, so there are two.
gem "sqlite3", "~> 2.9"
gem "zeitwerk", "~> 2.7"

# The web process. It has no Docker and no secrets of the services; the engine never loads these.
group :web do
  gem "hanami-router", "~> 3.0"
  gem "phlex", "~> 2.4"
  gem "puma", "~> 8.0"
  gem "rack", "~> 3.2"
end

group :development do
  gem "rack-test", "~> 2.2"
  gem "rake", "~> 13.3"
  gem "rspec", "~> 3.13"
  gem "standard", "~> 1.50"
end

# The documentation website, built to static files.
group :site do
  gem "kramdown", "~> 2.5"
  gem "kramdown-parser-gfm", "~> 1.1"
  gem "rouge", "~> 4.6"
end
