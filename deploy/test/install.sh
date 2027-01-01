#!/bin/sh
# Installs, updates and takes back Belay on a clean Ubuntu with systemd, in a container. Needs Docker, git and about two minutes.
# The releases are packed for real. Only their command line is replaced, by fake_cli.rb.
set -eu
cd "$(dirname "$0")/../.."

work=$(mktemp -d)
server=belay-install-test-$$
trap 'docker rm -f "$server" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

mkdir "$work/source" "$work/files"
git ls-files -z --cached --others --exclude-standard | tar --null -T - -cf - | tar -xf - -C "$work/source"
cp deploy/test/fake_cli.rb "$work/source/lib/belay/cli.rb"
info=lib/belay/release_info.rb
for version in 9.0.0 9.0.1 9.0.2; do
  sed "s/VERSION = .*/VERSION = \"$version\"/" $info >"$work/source/$info"
  docker build -q -f deploy/tarball.Dockerfile --output "$work/files" "$work/source"
done
cp deploy/install.sh deploy/test/on_the_server.sh "$work/files/"

docker build -q -t belay-install-test - <deploy/test/server.Dockerfile
docker run -d --name "$server" --privileged --tmpfs /run --tmpfs /run/lock -v "$work/files:/files:ro" belay-install-test
docker exec "$server" sh /files/on_the_server.sh
