#!/bin/bash
# Starts PDM's two services and stops the container if either of them ends.
set -euo pipefail
bin=/usr/libexec/proxmox
etc=/etc/proxmox-datacenter-manager lib=/var/lib/proxmox-datacenter-manager log=/var/log/proxmox-datacenter-manager

# A folder mounted from the host starts out owned by root. Same owners as the package sets.
chown root:www-data "$etc" "$log" && chmod 1770 "$etc" && chmod 755 "$log"
chown www-data:www-data "$lib"

if [[ -n ${PDM_ROOT_PASSWORD_FILE:-} ]]; then
  printf 'root:%s\n' "$(<"$PDM_ROOT_PASSWORD_FILE")" | chpasswd
fi

# The package's own upgrade steps run on install, when an image has no settings yet. Run them here
# when the settings come from an older version.
new=$(dpkg-query -f '${Version}' -W proxmox-datacenter-manager)
old=$(cat "$lib/.image-version" 2>/dev/null || true)
if [[ -n $old && $old != "$new" ]]; then
  if dpkg --compare-versions "$old" gt "$new"; then
    echo "The settings were last used by $old, which is newer than this image ($new)." >&2
  else
    echo "Upgrading settings from $old to $new"
    DPKG_MAINTSCRIPT_PACKAGE=proxmox-datacenter-manager DPKG_MAINTSCRIPT_NAME=postinst \
      /var/lib/dpkg/info/proxmox-datacenter-manager.postinst configure "$old"
  fi
fi
echo "$new" > "$lib/.image-version"

stop() { trap - TERM INT; kill "$priv" ${api:+"$api"} 2>/dev/null || true; wait; exit "${1:-0}"; }

"$bin/proxmox-datacenter-privileged-api" setup
"$bin/proxmox-datacenter-privileged-api" & priv=$!
trap stop TERM INT
for _ in {1..50}; do [[ -S /run/proxmox-datacenter-manager/priv.sock ]] && break; sleep 0.2; done
setpriv --reuid=www-data --regid=www-data --init-groups "$bin/proxmox-datacenter-api" & api=$!

wait -n || true
echo "One of the PDM services ended, stopping the container" >&2
stop 1
