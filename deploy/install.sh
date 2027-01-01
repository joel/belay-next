#!/bin/sh
# Installs or updates the engine of Belay on a server with systemd. docs: deploy/README.md
#
#   sudo sh install.sh 1.0.0      install this version, or update to it
#   sudo sh install.sh --back     return to the version that was installed before
#
#   --from ADDRESS                take the files from another place, such as file:///root/belay
#
# It writes to /opt/belay, /etc/systemd/system/belay.service and /usr/local/bin/belay. It makes the user "belay", the
# group "belay-web" and the folder /etc/belay when they are missing. It never changes belay.yml, a backup or the database.
set -eu
umask 022 # the engine's user must be able to read what root puts here

home=/opt/belay
settings=/etc/belay/belay.yml
unit=/etc/systemd/system/belay.service

say() { echo "==> $*"; }
fail() {
  echo "$*" >&2
  exit 1
}

# Everything is in functions, so a download of this script that broke off halfway does nothing.
main() {
  version='' from='' back=''
  while [ $# -gt 0 ]; do
    case $1 in
      --back) back=yes ;;
      --from)
        [ $# -gt 1 ] || usage
        from=$2
        shift
        ;;
      -*) usage ;;
      *) version=${1#v} ;;
    esac
    shift
  done
  check_server
  trap leave EXIT
  trap 'exit 130' HUP INT TERM # so that leave also runs when somebody loses patience or the connection
  if [ -n "$back" ]; then
    go_back
  else
    echo "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.]+)?' || usage
    install_version
  fi
}

usage() {
  fail "Say which version: sudo sh install.sh 1.0.0
Or go back to the one before: sudo sh install.sh --back"
}

check_server() {
  [ "$(id -u)" = 0 ] || fail "This needs root. Start it with sudo."
  [ -d /run/systemd/system ] || fail "This server does not use systemd. Run Belay in containers instead: see compose.yaml."
  docker compose version >/dev/null 2>&1 || fail "Docker with its compose plugin is missing. Install that first."
  getent group docker >/dev/null || fail "There is no group named docker, and the engine needs it to use Docker."
  if [ -n "$(docker ps -q --filter 'name=^belay-engine$' 2>/dev/null)" ]; then
    fail "An engine of Belay runs in a container here already, and two would work against each other. Stop that one first: docker stop belay-engine"
  fi
  if [ -e $unit ] && ! grep -q "^ExecStart=$home/current/" $unit && [ ! -e $home/pyvenv.cfg ]; then
    fail "$unit is not from this script, so it was left alone. Move it away first."
  fi
  if [ -e $home/pyvenv.cfg ]; then
    fail "The first generation of Belay lives in $home. Nothing was changed. To make room and keep it for later:
  sudo systemctl disable --now belay
  sudo mv $home /opt/belay-classic
  sudo mv $unit /opt/belay-classic/
Its settings in $settings have to be looked through as well. Then start this again."
  fi
}

install_version() {
  new=$home/releases/$version
  old=$(release current)
  mkdir -p $home/releases
  if [ -d "$new" ]; then
    say "Belay $version is on this server already, so there is nothing to download."
  else
    fetch
  fi
  prepare
  if [ "$old" = "$version" ] && cmp -s "$new/deploy/belay.service" $unit && systemctl is-active -q belay; then
    say "Belay $version is installed and running. Nothing to do."
    return
  fi
  # A version that did not stay up is no way back. The one before it still is. But the owner may have repaired it since.
  if systemctl is-active -q belay; then rm -f $home/current/did-not-stay-up; fi
  if [ -n "$old" ] && [ "$old" != "$version" ] && [ ! -e $home/current/did-not-stay-up ]; then keep=$old; fi
  switch "$version" "${keep:-}"
  say "Belay $version is installed."
}

go_back() {
  before=$(release previous)
  [ -n "$before" ] || fail "There is no earlier version on this server to go back to."
  switch "$before" "$(release current)"
  say "Belay $before is back. To undo this, run the same command again."
}

# The version that a link points at, or nothing.
release() {
  [ ! -d "$home/$1" ] || basename "$(readlink -f "$home/$1")"
}

# Unpacks into a folder of its own and moves it when it is complete and has run once. So a folder in releases/ is always whole.
fetch() {
  name=belay-$version-linux-$(uname -m)
  from=${from:-https://github.com/joel/belay-next/releases/download/v$version}
  work=$(mktemp -d $home/unpack.XXXXXX)
  say "Downloading Belay $version from $from"
  curl -fsSL --retry 3 -o "$work/$name.tar.gz" "$from/$name.tar.gz" ||
    fail "There is no Belay $version for this kind of server ($(uname -m)) at $from."
  curl -fsSL --retry 3 -o "$work/SHA256SUMS" "$from/SHA256SUMS" || fail "The list of checksums is missing at $from."
  say "Comparing the checksum"
  (cd "$work" && grep -F "  $name.tar.gz" SHA256SUMS | sha256sum --check --strict --status) ||
    fail "The download is damaged or is not what was released: its checksum differs. Nothing was changed."
  tar -xzf "$work/$name.tar.gz" -C "$work" --no-same-owner
  say "Trying whether it runs here"
  tries_well "$work/$name" || fail "Belay $version does not run on this server. Nothing was changed."
  mv "$work/$name" "$new"
}

# Starts the engine's command, and loads the one library that was built for a certain kind of system.
tries_well() {
  "$1/belay" --version && "$1/ruby/bin/ruby" -r "$1/vendor/bundler/setup" -r sqlite3 -e ""
}

prepare() {
  if ! getent passwd belay >/dev/null; then
    say "Making the user belay, which cannot log in"
    useradd --system --user-group --home-dir /var/lib/belay --no-create-home --shell /usr/sbin/nologin belay
  fi
  # The web page's container runs with this group. systemd gives a program only groups that exist on the server.
  getent group 10001 >/dev/null || groupadd --gid 10001 belay-web
  mkdir -p /etc/belay
}

# Puts a release in place. The engine has to stop first: one that is still working would otherwise load files of both releases.
switch() {
  if systemctl is-active -q belay; then
    say "Stopping the engine. If it is in the middle of an update, it finishes that first. This can take up to an hour."
    stopped=yes
  fi
  [ ! -e $unit ] || systemctl stop belay # also one that keeps crashing, which systemd does not call active
  say "Putting Belay $1 in place"
  point current "$1"
  [ -z "$2" ] || point previous "$2"
  install -m 644 $home/current/deploy/belay.service $unit
  ln -sfn $home/current/belay /usr/local/bin/belay
  systemctl daemon-reload
  systemctl enable -q belay
  forget_older
  start
}

# A link is replaced in one step, so it always points at a whole release.
point() {
  ln -sfn "releases/$2" "$home/$1.new"
  mv -T "$home/$1.new" "$home/$1"
}

start() {
  stopped=''
  if [ ! -e $settings ]; then
    say "Not started yet, because there is no $settings. Write it, check it with: sudo belay config
    Then start the engine: sudo systemctl start belay"
    return
  fi
  say "Starting the engine"
  systemctl start belay || true
  sleep 5
  rm -f $home/current/did-not-stay-up
  systemctl is-active -q belay && return
  touch $home/current/did-not-stay-up
  journalctl -u belay -n 10 --no-pager -o cat >&2 || true
  [ -z "$(release previous)" ] || back="
To return to Belay $(release previous): sudo sh $home/current/deploy/install.sh --back"
  fail "The engine does not stay up; its last words are above.$back"
}

# What is installed and the one before stay.
forget_older() {
  for folder in "$home"/releases/*; do
    case $(basename "$folder") in
      "$(release current)" | "$(release previous)") ;;
      *)
        say "Removing Belay $(basename "$folder")"
        rm -rf "$folder"
        ;;
    esac
  done
}

leave() {
  [ -z "${work:-}" ] || rm -rf "$work"
  [ -z "${stopped:-}" ] || systemctl start belay || true # something failed while the engine was stopped
}

main "$@"
