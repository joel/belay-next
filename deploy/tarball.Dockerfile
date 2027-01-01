# The engine for a server: Belay, its two gems and a Ruby of its own, in one file. The server needs nothing else but Docker.
#
#   docker build -f deploy/tarball.Dockerfile --output tmp/dist .
#
# It is built for the architecture it runs on; choose another one with --platform. deploy/README.md explains why it is made like this.

# The Ruby that mise installs. The author can replace these files, so a checksum that no longer fits stops the build.
# docs/internals/releasing.md says how to change the version.
FROM scratch AS ruby-amd64
ADD --checksum=sha256:fe54ca1176e9873a9b4da404d3d624e3a11c2027afcc80a69bbd498428135612 \
  https://github.com/jdx/ruby/releases/download/4.0.10/ruby-4.0.10.x86_64_linux.tar.gz /ruby.tar.gz

FROM scratch AS ruby-arm64
ADD --checksum=sha256:b4ed8f26768cc343e27ec47277be0848f7c3c5643a4e559e9242fee8d7dfa7a7 \
  https://github.com/jdx/ruby/releases/download/4.0.10/ruby-4.0.10.arm64_linux.tar.gz /ruby.tar.gz

ARG TARGETARCH
FROM ruby-$TARGETARCH AS upstream

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS build
# binutils makes the files smaller. There is no compiler here on purpose: a gem that needs one cannot be in the engine.
RUN apt-get update && apt-get install -y --no-install-recommends binutils ca-certificates
WORKDIR /release
COPY --from=upstream /ruby.tar.gz /tmp/
RUN mkdir ruby && tar -xzf /tmp/ruby.tar.gz --strip-components=1 -C ruby
COPY Gemfile Gemfile.lock ./
RUN BUNDLE_WITHOUT=web:development:site BUNDLE_FROZEN=true BUNDLE_PATH=vendor BUNDLE_VERSION=system ruby/bin/bundle install --standalone

# From 465 MB to 34: documentation, files for compiling, gems that the engine must not use, libraries for
# other versions of Ruby, and debug symbols.
RUN set -eu; \
  rm -rf ruby/include ruby/libexec ruby/share ruby/lib/*.a ruby/lib/pkgconfig; \
  rm -rf vendor/ruby/*/cache vendor/ruby/*/gems/*/lib/*/3.? vendor/ruby/*/gems/*/lib/*/4.1; \
  cd ruby/lib/ruby/gems/*/ && rm -rf cache extensions gems specifications/*.gemspec && cd /release; \
  find ruby/bin -type f ! -name ruby -delete; \
  find ruby/bin/ruby ruby/lib vendor -type f '(' -name ruby -o -name '*.so' ')' -exec strip --strip-unneeded {} +; \
  mkdir licenses && cp /usr/share/common-licenses/Apache-2.0 /usr/share/common-licenses/LGPL-2.1 licenses/

COPY . .
RUN mv deploy/launcher belay && mv deploy/NOTICES.md licenses/README.md

# The engine must start, open a database, and load every file except those of the web page, with nothing but what is packed here.
RUN set -eu; \
  ./belay --version; \
  ruby/bin/ruby -r./vendor/bundler/setup -Ilib -rbelay -rsqlite3 -e ' \
    SQLite3::Database.new(":memory:").execute("select 1"); \
    (Belay.constants - [:Web]).map { Belay.const_get(it) }.grep(Module).each { Zeitwerk::Loader.eager_load_namespace(it) }'

# Names, owners and dates are fixed, so the same source gives the same file.
RUN set -eu; \
  version=$(ruby/bin/ruby -Ilib -rbelay/release_info -e 'puts Belay::ReleaseInfo::VERSION'); \
  name=belay-$version-linux-$(uname -m); \
  mkdir /out; \
  tar -c --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 --transform="s,^\.,$name," . | gzip -9n > "/out/$name.tar.gz"; \
  ls -l /out

FROM scratch
COPY --from=build /out/ /
