#!/bin/bash
# Writes the newest released PDM version, and the source commits it was built from, to upstream.env.
set -euo pipefail
cd "$(dirname "$0")"
repo=http://download.proxmox.com/debian/pdm/dists/trixie
list="pdm-no-subscription/binary-amd64/Packages.gz"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Only believe a package list that Proxmox signed.
curl -fsS --retry 3 "$repo/InRelease" -o "$tmp/InRelease"
gpgv -q --keyring ./proxmox-archive-keyring.gpg --output "$tmp/Release" "$tmp/InRelease"
curl -fsS --retry 3 "$repo/$list" -o "$tmp/Packages.gz"
sum=$(awk -v f="$list" '/^[A-Z]/{s=($1=="SHA256:")} s && $3==f {print $1}' "$tmp/Release")
[[ -n $sum ]]; echo "$sum  $tmp/Packages.gz" | sha256sum -c --quiet

git clone -q --bare https://git.proxmox.com/git/proxmox-datacenter-manager.git "$tmp/src"

# Proxmox doesn't tag releases. The commit that added the version to the changelog is the release.
release() { # <package> <changelog>
  local v c
  v=$(gzip -dc "$tmp/Packages.gz" | awk -v p="$1" '$1=="Package:"{m=($2==p)} m && $1=="Version:"{print $2}' | sort -V | tail -1)
  [[ $v =~ ^[0-9][0-9A-Za-z.~+-]*$ ]] || { echo "No version of $1 in the package list" >&2; return 1; }
  c=$(git -C "$tmp/src" log --format=%H -S"$1 ($v)" HEAD -- "$2" | tail -1)
  [[ -n $c ]] || { echo "$1 $v is released, but its source isn't public yet" >&2; return 1; }
  echo "$v $c"
}
pdm=$(release proxmox-datacenter-manager debian/changelog)
ui=$(release proxmox-datacenter-manager-ui ui/debian/changelog)
cat > upstream.env <<EOF
PDM_VERSION=${pdm% *}
PDM_COMMIT=${pdm#* }
UI_VERSION=${ui% *}
UI_COMMIT=${ui#* }
EOF
cat upstream.env
