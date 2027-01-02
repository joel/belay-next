#!/bin/sh
# Tries the image in its three jobs, with the limits it has in real life. Needs Docker.
#   deploy/test/image.sh [IMAGE]     without an image it builds one
set -eu
cd "$(dirname "$0")/../.."

image=${1:-belay-image-test}
[ $# -gt 0 ] || docker build -q -t "$image" .
trap 'docker rm -fv "$page" >/dev/null 2>&1 || true' EXIT
page=belay-image-test-$$

wrong() {
  echo "WRONG: $*"
  exit 1
}
is() { [ "$2" = "$3" ] || wrong "$1: expected '$2', got '$3'"; }

# A plugin: no network, no rights, nothing to write to. It gets a line of JSON and answers with one.
plugin() {
  echo '{"name":"photos"}' | docker run --rm -i --network none --read-only --tmpfs /tmp:size=16m --user 65534:65534 --cap-drop ALL \
    --security-opt no-new-privileges --pids-limit 64 --memory 256m --memory-swap 256m "$image" "$@"
}
# shellcheck disable=SC2016 # the code is Ruby
is "a plugin in Ruby" '{"answer":"photos"}' "$(plugin ruby -rjson -e 'puts JSON.generate(answer: JSON.parse($stdin.gets)["name"])')"
is "a plugin in shell" '{"answer":"photos"}' "$(plugin sh -c 'jq -c "{answer: .name}"')"

# The engine has what it needs to work with Docker.
docker run --rm "$image" sh -c 'docker --version && docker compose version'

# The page: nobody's user, a disk that cannot be written to, and no engine behind it yet.
docker run -d --name "$page" --read-only --cap-drop ALL --security-opt no-new-privileges -v /data -p 127.0.0.1::8080 "$image" >/dev/null
is "the user" "10001 10001 10001" "$(docker exec "$page" sh -c 'echo $(id -u) $(id -g) $(id -G)')"
address=$(docker port "$page" 8080)
tries=0
until status=$(curl -s -o /dev/null -w '%{http_code}' "http://$address/"); do
  tries=$((tries + 1))
  [ $tries -lt 20 ] || { docker logs "$page"; wrong "the page does not answer"; }
  sleep 1
done
echo "the page answers with $status"
[ "$status" != 500 ] || { docker logs "$page"; wrong "the page is broken"; }
echo "the image works"
