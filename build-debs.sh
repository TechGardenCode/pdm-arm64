#!/bin/bash
# build-debs.sh <backend commit> <UI commit>: leaves the packages in /out
set -euo pipefail
src=/work/pdm
as_build() { runuser -u build -- "$@"; }

checkout() { # <commit>: a clean copy of that commit, with our patches
  cd "$src"
  as_build git reset -q --hard
  as_build git clean -qfdx
  as_build git checkout -q "$1"
  as_build git submodule update -q --init
  for p in /patches/*.patch; do
    if as_build git apply --check "$p"; then
      as_build git apply "$p"
    elif as_build git apply --check --reverse "$p" 2>/dev/null; then
      echo "$p is already in upstream, it can be deleted"
    else
      echo "$p no longer applies to $1" >&2
      exit 1
    fi
  done
}
needs() { mk-build-deps --install --remove --tool 'apt-get -y --no-install-recommends' "$1"; }

as_build git clone -q https://git.proxmox.com/git/proxmox-datacenter-manager.git "$src"
install -d /out

checkout "$1"
needs debian/control
# Debug data for every crate takes more memory than a small build machine has.
sed -i 's/-C debuginfo=2/-C debuginfo=0/; s/^debug = true$/debug = false/' /usr/share/cargo/bin/cargo
grep -q -- '-C debuginfo=0' /usr/share/cargo/bin/cargo
as_build make deb-api
cp ./*.deb /out/

# The UI comes second on purpose: its own list of requirements misses proxmox-subscription, which
# the backend's list has.
checkout "$2"
needs ui/debian/control
as_build make -C ui deb
cp ui/*.deb /out/
