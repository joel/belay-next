# Notes: one small app in many versions. DOES says how this version misbehaves; see start.sh.
FROM busybox:1.36
COPY start.sh count-notes /bin/
COPY cgi-bin /www/cgi-bin
VOLUME /data
ARG V
ARG DOES=works
ARG BUILD=1
ENV APP_VERSION=$V DOES=$DOES
LABEL org.opencontainers.image.version=$V test.build=$BUILD
CMD ["start.sh"]
