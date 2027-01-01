# One image for three jobs:
#   the web page        belay web       (the default)
#   the engine          belay engine    (as root, with the Docker socket; see compose.yaml)
#   plugins             ruby or sh, with jq, inside the limits that the engine sets
#
# There is no ENTRYPOINT, because a plugin names its own program. The images below are pinned to exact content; Dependabot moves the pins.

FROM docker:29-cli@sha256:cc8dfc3346c62e18fef4a763004e6a4a09edbe23c2796b5a531bc416fea27439 AS docker

FROM ruby:4.0.10-alpine@sha256:2683bb75460193a2a7c3bb63189929587a224bcdeeb01247361350a588969208 AS gems
RUN apk add --no-cache build-base
WORKDIR /opt/belay
COPY Gemfile Gemfile.lock ./
# "standalone" writes vendor/bundler/setup.rb, which bin/belay loads instead of Bundler. Some gems bring a library for each Ruby; one is enough.
RUN BUNDLE_WITHOUT=development:site BUNDLE_FROZEN=true BUNDLE_PATH=vendor BUNDLE_VERSION=system bundle install --standalone \
  && rm -rf vendor/ruby/*/cache vendor/ruby/*/gems/*/ext vendor/ruby/*/gems/*/lib/*/3.? vendor/ruby/*/gems/*/lib/*/4.1

FROM ruby:4.0.10-alpine@sha256:2683bb75460193a2a7c3bb63189929587a224bcdeeb01247361350a588969208
LABEL org.opencontainers.image.source=https://github.com/joel/belay-next
LABEL org.opencontainers.image.description="Careful updates for Docker Compose services"
LABEL org.opencontainers.image.licenses=MIT
# jq is for plugins. git is for "belay plugin add https://...", and with ssh also for registries of plugins in a private repository.
RUN apk add --no-cache git jq openssh-client tzdata
COPY --from=docker /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker /usr/local/libexec/docker/cli-plugins/docker-compose /usr/local/libexec/docker/cli-plugins/docker-compose
COPY --from=gems /opt/belay/vendor /opt/belay/vendor
COPY . /opt/belay
# ssh refuses to work for a user without a name.
RUN ln -s /opt/belay/bin/belay /usr/local/bin/belay && install -d -o 10001 -g 10001 /data \
  && addgroup -g 10001 belay && adduser -D -H -h / -s /sbin/nologin -u 10001 -G belay belay
USER 10001:10001
CMD ["belay", "web"]
