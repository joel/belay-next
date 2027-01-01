#!/bin/sh
if [ "$DOES" = answers_500 ]; then printf 'HTTP/1.0 500 Oops\r\n\r\nsomething went wrong\n'; exit; fi
printf 'Content-Type: text/plain\r\n\r\n%s %s %s\n' "$APP_VERSION" "$(count-notes)" "$WELCOME$GREETING"
