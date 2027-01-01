#!/bin/sh
# The story of one server, told inside the container that install.sh starts.
set -eu
diary=/var/lib/belay/diary

the() { echo; echo "### $*"; }
install() { sh /files/install.sh --from file:///tmp/release "$@"; }
wrong() {
  echo "WRONG: $*"
  cat $diary 2>/dev/null || true
  journalctl -u belay -n 30 --no-pager || true
  exit 1
}
runs() {
  [ "$(belay --version)" = "belay $1" ] || wrong "the command should be that of Belay $1"
  systemctl is-active -q belay || wrong "Belay $1 should run"
}
# As the web page does it: another user, and nothing but this folder mounted.
page_reaches_the_engine() {
  mkdir -p /mnt/run
  mount --bind /var/lib/belay/run /mnt/run
  setpriv --reuid=10001 --regid=10001 --clear-groups /opt/belay/current/ruby/bin/ruby -rsocket -e 'UNIXSocket.new("/mnt/run/engine.sock")' ||
    wrong "the page should be able to use the socket"
  umount /mnt/run
}
last_words() { [ "$(tail -n 1 $diary)" = "$*" ] || wrong "the diary should end with: $*"; }
refuses() {
  sentence=$1
  shift
  if "$@" >/tmp/out 2>&1; then wrong "this should have been refused: $*"; fi
  cat /tmp/out
  grep -q "$sentence" /tmp/out || wrong "the refusal should say: $sentence"
}

until [ -S /run/systemd/private ]; do sleep 1; done
systemctl is-system-running --wait >/dev/null || true # "degraded" is normal in a container
cp -R /files /tmp/release
(cd /tmp/release && sha256sum -- * >/tmp/sums && mv /tmp/sums SHA256SUMS)
command -v ruby gcc cc make && wrong "this is not a clean server"

the "first generation is left alone"
mkdir -p /opt/belay && touch /opt/belay/pyvenv.cfg
refuses "first generation" install 9.0.0
rm -r /opt/belay
echo "ExecStart=/somewhere/else" >/etc/systemd/system/belay.service
refuses "not from this script" install 9.0.0
rm /etc/systemd/system/belay.service

the "damaged download changes nothing"
cp /tmp/release/SHA256SUMS /tmp/sums
sed -i 's/^...../00000/' /tmp/release/SHA256SUMS
refuses "checksum" install 9.0.0
[ -z "$(ls /opt/belay/releases)" ] || wrong "nothing should be installed"
cp /tmp/sums /tmp/release/SHA256SUMS
refuses "no Belay 8.0.0" install 8.0.0
refuses "Say which version" install 9.0

the "without belay.yml it is installed, but not started"
install 9.0.0
[ "$(belay --version)" = "belay 9.0.0" ] || wrong "the command should be there"
systemctl is-active -q belay && wrong "it should wait for belay.yml"

the "the same again, now with belay.yml"
echo "services: {}" >/etc/belay/belay.yml
sum=$(sha256sum /etc/belay/belay.yml)
install 9.0.0
runs 9.0.0
last_words "9.0.0 started as $(id -u belay)"
page_reaches_the_engine
pid=$(systemctl show -P MainPID belay)
install 9.0.0
[ "$(systemctl show -P MainPID belay)" = "$pid" ] || wrong "a second time should not restart the engine"
refuses "no earlier version" install --back

the "an update waits for the engine, which finishes with its own files"
install 9.0.1
runs 9.0.1
grep -qx "9.0.0 finished, with releases/9.0.0" $diary || wrong "9.0.0 should have finished by itself"

the "the same version again does not forget the way back"
install 9.0.1
install --back
runs 9.0.0
install --back
runs 9.0.1

the "a version that does not stay up"
touch /etc/belay/break-9.0.2
refuses "does not stay up" install 9.0.2
[ ! -e /opt/belay/releases/9.0.0 ] || wrong "only the version before should be kept"
install 9.0.0
runs 9.0.0
sh /opt/belay/current/deploy/install.sh --back
runs 9.0.1

the "a version that the owner repaired is a way back"
touch /etc/belay/break-9.0.0
refuses "does not stay up" install 9.0.0
rm /etc/belay/break-9.0.0
systemctl restart belay
install 9.0.1
install --back
runs 9.0.0

the "somebody gives up while the engine is finishing an update"
timeout --signal=INT 1 sh /files/install.sh --from file:///tmp/release 9.0.1 || true
runs 9.0.0

the "a link that the engine's user has planted opens no other folder"
systemctl stop belay
before=$(stat -c '%a %U %G' /etc/cron.d)
mv /var/lib/belay/run /var/lib/belay/run-before
ln -s /etc/cron.d /var/lib/belay/run
systemctl start belay || true
sleep 2
[ "$(stat -c '%a %U %G' /etc/cron.d)" = "$before" ] || wrong "/etc/cron.d was opened: $(stat -c '%a %U %G' /etc/cron.d)"
systemctl stop belay
rm /var/lib/belay/run
mv /var/lib/belay/run-before /var/lib/belay/run
systemctl reset-failed belay || true
systemctl start belay
sleep 2
runs 9.0.0

the "the engine runs as the owner of the compose folders"
useradd --create-home somebody
mkdir -p /etc/systemd/system/belay.service.d
printf '[Service]\nUser=somebody\n' >/etc/systemd/system/belay.service.d/override.conf
systemctl daemon-reload
systemctl stop belay
chown root:root /var/lib/belay/run # as when Docker made it, because the page was started first
install 9.0.1
runs 9.0.1
last_words "9.0.1 started as $(id -u somebody)"
page_reaches_the_engine

the "nothing of the owner was touched, and nothing is left behind"
[ "$(sha256sum /etc/belay/belay.yml)" = "$sum" ] || wrong "belay.yml changed"
[ -z "$(find /opt/belay -maxdepth 1 -name 'unpack.*')" ] || wrong "a download was left behind"
systemd-analyze verify /etc/systemd/system/belay.service
systemd-analyze security --no-pager belay | tail -n 1
du -sh /opt/belay/releases/9.0.1
echo
echo "the installation works"
