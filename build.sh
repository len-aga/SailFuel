#!/bin/sh
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
if [ "${1:-}" = "--with-app-id" ]; then
    python3 -c 'import base64, sys; from pathlib import Path; key = sys.stdin.read().strip(); assert key and key.isascii() and all(33 <= ord(c) <= 126 for c in key), "Invalid Application-ID"; Path(sys.argv[1]).write_bytes(base64.b64encode(key.encode("ascii")))' "$work/client.dat"
fi
if ! command -v rpmbuild >/dev/null; then
    tools="$HOME/.cache/sailupp-plus/rpm-tools"
    export RPM_CONFIGDIR="$tools/usr/lib/rpm"
    export LD_LIBRARY_PATH="$tools/usr/lib/x86_64-linux-gnu"
    export PATH="$tools/usr/bin:$PATH"
fi
mkdir -p dist
rpmbuild -bb --define "_topdir $work" --define "source_dir $PWD" \
    --define '__os_install_post %{nil}' --define '_binary_payload w3.gzdio' harbour-sailfuel.spec
mv "$work"/RPMS/noarch/*.rpm dist/
