# syntax=docker/dockerfile:1.7

# symbanta-dashboard - the analytics dashboard for symbanta
#
# SPDX-License-Identifier: MIT
# Copyright © Josep Bigorra <jjbigorra@gmail.com>

# The dashboard is a static bundle, so its image is two stages: Node builds
# `dist' from the sources, and nginx serves it.
#
# The bundle is built once and never changes afterwards, which is why the API
# origin is a *build* argument and not a runtime one: Vite inlines
# `VITE_API_BASE_URL' into the JavaScript.  Left empty, the dashboard calls the
# production API it was written against -
# `https://api.symbanta.jointhefreeworld.org' - which is the origin the API's
# CORS allow-list names.  A deployment that fronts both under one hostname
# builds with `--build-arg VITE_API_BASE_URL=https://that.hostname'.
#
# The server listens on 127.0.0.1:50056: the port belongs to the reverse proxy
# in front of it (heks-vps's `symbanta-dashboard-proxy' upstream), and the
# container is run with the host's network namespace so the proxy's loopback
# reaches it.

FROM docker.io/library/node:22-alpine AS builder

ARG VERSION=dev
ARG VITE_API_BASE_URL=

WORKDIR /src

# The lock file is the dependency list: `npm ci' installs exactly it.
COPY package.json package-lock.json ./
RUN npm ci

COPY . .

# `npm run build' is `tsc -b && vite build'.
RUN VITE_API_BASE_URL="${VITE_API_BASE_URL}" npm run build

FROM docker.io/library/nginx:1.29-alpine AS runtime

ARG VERSION=dev

LABEL org.opencontainers.image.title="symbanta-dashboard" \
      org.opencontainers.image.description="The analytics dashboard for symbanta" \
      org.opencontainers.image.url="https://github.com/jjba23/symbanta-dashboard" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}"

# The whole config, not a vhost: it has to move the pid and the temp paths to
# /tmp and drop the `user` directive, because the image runs as the uid of
# whoever starts it and the stock config wants root (see the file).
COPY packaging/container/nginx.conf /etc/nginx/nginx.conf
COPY --from=builder /src/dist /usr/share/nginx/html

EXPOSE 50056

CMD ["nginx", "-g", "daemon off;"]
