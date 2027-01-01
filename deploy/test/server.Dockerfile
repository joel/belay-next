# A server as somebody has it at home: Ubuntu, systemd and Docker. No Ruby and no compiler.
FROM docker:29-cli AS docker

FROM ubuntu:26.04
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl systemd systemd-sysv && groupadd --system docker
COPY --from=docker /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker /usr/local/libexec/docker/cli-plugins/docker-compose /usr/local/libexec/docker/cli-plugins/docker-compose
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
