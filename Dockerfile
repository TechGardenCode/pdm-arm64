# Unofficial arm64 build of Proxmox Datacenter Manager, from Proxmox's own source.
# The versions and commits come from upstream.env, which check-upstream.sh keeps current.

FROM debian:trixie AS base
COPY proxmox-archive-keyring.gpg /usr/share/keyrings/
# Proxmox has no arm64 "pdm" repository. Only its architecture-independent packages are used
# from there, and apt only offers those through the amd64 list.
RUN set -eu; \
    repo() { echo "deb [arch=$3 signed-by=/usr/share/keyrings/proxmox-archive-keyring.gpg] http://download.proxmox.com/debian/$1 trixie $2"; }; \
    { repo devel main arm64; repo pve pve-no-subscription arm64; repo pdm pdm-no-subscription amd64; } > /etc/apt/sources.list.d/proxmox-build.list; \
    dpkg --add-architecture amd64

FROM base AS build
RUN apt-get update && apt-get install -y --no-install-recommends build-essential ca-certificates devscripts equivs git lintian
# Debug data is stripped from the packages anyway, and needs many GB of memory to produce.
RUN useradd -m build && install -d -o build /work && \
    git config --system url."https://git.proxmox.com/git/".insteadOf "git://git.proxmox.com/git/"
ENV DEB_BUILD_OPTIONS="parallel=4 noautodbgsym"
WORKDIR /work
COPY patches /patches
COPY build-deb.sh /usr/local/bin/

FROM build AS backend
ARG PDM_COMMIT
RUN build-deb.sh "$PDM_COMMIT" . deb-api

FROM build AS ui
ARG UI_COMMIT
RUN build-deb.sh "$UI_COMMIT" ui deb

FROM base
COPY --from=backend /out/ /tmp/debs/
COPY --from=ui /out/ /tmp/debs/
RUN set -eu; export DEBIAN_FRONTEND=noninteractive; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl /tmp/debs/*.deb; \
    test -z "$(dpkg-query -f '${Package}:${Architecture}\n' -W | grep ':amd64$')"; \
    rm -rf /tmp/debs /var/lib/apt/lists/* /etc/apt/sources.list.d/proxmox-build.list /etc/apt/sources.list.d/pdm-enterprise.sources; \
    dpkg --remove-architecture amd64; \
    rm -rf /etc/proxmox-datacenter-manager/auth
COPY entrypoint.sh /usr/local/bin/
VOLUME ["/etc/proxmox-datacenter-manager", "/var/lib/proxmox-datacenter-manager", "/var/log/proxmox-datacenter-manager"]
EXPOSE 8443
HEALTHCHECK --start-period=30s CMD curl -fsSk -o /dev/null https://localhost:8443/
ENTRYPOINT ["entrypoint.sh"]
