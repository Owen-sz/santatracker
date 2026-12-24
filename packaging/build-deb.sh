#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
rm -rf build/deb build/deb-root
mkdir -p dist
meson setup build/deb --prefix=/usr
version=$(meson introspect build/deb --projectinfo | python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])')
root=$PWD/build/deb-root
DESTDIR=$root meson install -C build/deb
install -Dm644 packaging/copyright "$root/usr/share/doc/plasma-widget-santatracker/copyright"
mkdir "$root/DEBIAN"
sed "s/@VERSION@/$version/" packaging/control.in > "$root/DEBIAN/control"
dpkg-deb --root-owner-group --build "$root" "dist/plasma-widget-santatracker_${version}_all.deb"
