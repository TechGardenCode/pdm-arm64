#!/bin/bash
# build-deb.sh <commit> <dir with debian/control> <make target>: leaves the packages in /out
set -euo pipefail
commit=$1 dir=$2 target=$3

runuser -u build -- git clone -q https://git.proxmox.com/git/proxmox-datacenter-manager.git /work/pdm
cd /work/pdm
runuser -u build -- git checkout -q "$commit"
runuser -u build -- git submodule update -q --init

for p in /patches/*.patch; do
  if runuser -u build -- git apply --check "$p"; then
    runuser -u build -- git apply "$p"
  elif runuser -u build -- git apply --check --reverse "$p" 2>/dev/null; then
    echo "$p is already in upstream, it can be deleted"
  else
    echo "$p no longer applies to $commit" >&2
    exit 1
  fi
done

mk-build-deps --install --remove --tool 'apt-get -y --no-install-recommends' "$dir/debian/control"
# debuginfo=2 for every crate takes more memory than a small build machine has.
sed -i 's/-C debuginfo=2/-C debuginfo=0/; s/^debug = true$/debug = false/' /usr/share/cargo/bin/cargo
grep -q -- '-C debuginfo=0' /usr/share/cargo/bin/cargo

runuser -u build -- make -C "$dir" "$target"
install -d /out
cp "$dir"/*.deb /out/
cd / && rm -rf /work/pdm
