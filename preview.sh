#!/usr/bin/env bash

set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
package_dir="$project_dir/package"

if ! command -v plasmoidviewer >/dev/null 2>&1; then
    cat >&2 <<'EOF'
plasmoidviewer was not found. It ships in the plasma-sdk package:
  Fedora:          sudo dnf install plasma-sdk
  Fedora Atomic /
  Bazzite:         rpm-ostree install plasma-sdk   (then reboot)
                   or run this script inside a distrobox with plasma-sdk installed
EOF
    exit 1
fi

cleanup() {
    kill "$panel_pid" "$popup_pid" 2>/dev/null || true
}

trap cleanup EXIT INT TERM

plasmoidviewer \
    --applet "$package_dir" \
    --formfactor horizontal \
    --location bottomedge &
panel_pid=$!

plasmoidviewer \
    --applet "$package_dir" \
    --formfactor application \
    --size 500x300 &
popup_pid=$!

wait
