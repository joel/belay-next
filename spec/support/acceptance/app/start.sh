#!/bin/sh
# Notes keeps one note per line in /data/notes.txt. What goes wrong is chosen when the image is built.
# /flags is a folder that a copy gets empty, so a flag reaches the real service only.
trap 'exit 0' TERM INT
fatal() { echo "fatal: $*"; exit 1; }

[ -e /flags/nothing-starts ] && fatal "the disk is not there"
cd /data || fatal "no data"
if [ "$DOES" != migrates ] && [ -e notes.v2 ]; then fatal "these notes were written by a newer version"; fi
[ -e notes.v2 ] || [ -e notes.txt ] || : > notes.txt

case "$DOES" in
  loses_notes) : > notes.txt ;;
  dies_at_start) echo broken > notes.txt; fatal "cannot open the new index" ;;
  fails_for_real) if [ -e /flags/real ]; then echo broken > notes.txt; rm -rf attachments; fatal "cannot open the new index"; fi ;;
  loses_attachments_for_real) if [ -e /flags/real ]; then rm -rf attachments; mkdir attachments; fi ;;
  migrates) [ -e notes.v2 ] || { sed 's/^/2: /' notes.txt > notes.v2 && rm notes.txt; } ;;
  needs_welcome)
    [ -z "$GREETING" ] || fatal "GREETING is gone, use WELCOME"
    [ -n "$WELCOME" ] || fatal "WELCOME is missing" ;;
  logs_an_error) echo "ERR cannot reach the mail server" ;;
esac

httpd -f -p "${BIND:-0.0.0.0}:${PORT:-8000}" -h /www &
case "$DOES" in
  dies_later) [ -e /tmp/died ] || { : > /tmp/died; sleep 6 & wait $!; fatal "out of memory"; } ;;
  restarts_slowly) sleep 4 & wait $!; fatal "lost the connection" ;;
esac
wait
