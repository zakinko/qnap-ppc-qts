#!/bin/sh
#
# setup.sh: make this Alpine ready to cross build aports for ppc.  The packages
# go to /w/pkgs, and so does the public key that signed them, for a later run.

set -eu
apk add -q alpine-sdk abuild build-base git bash python3 perl flex bison \
    texinfo gawk gmp-dev mpfr-dev mpc1-dev isl-dev zlib-dev zstd-dev \
    autoconf automake libtool sudo qemu-ppc file rsync linux-headers

mkdir -p /w/pkgs/keys /var/cache/distfiles
id b >/dev/null 2>&1 || adduser -D b
addgroup b abuild
echo 'b ALL=(ALL) NOPASSWD: ALL' >> /etc/sudoers
chgrp abuild /var/cache/distfiles
chmod 775 /var/cache/distfiles

if [ ! -d /w/aports ]; then
	git init -q /w/aports
	git -C /w/aports fetch -q --depth 1 \
	    https://github.com/alpinelinux/aports.git "$(cat ci/aports)"
	git -C /w/aports checkout -q FETCH_HEAD
	# say which of its needs are for ppc; without that a cross build
	# installs all of them for this machine only
	cat >> /w/aports/main/dropbear/APKBUILD <<'X'
makedepends_build="autoconf automake"
makedepends_host="zlib-dev linux-headers utmps-dev utmps-static skalibs-static"
makedepends="$makedepends_build $makedepends_host"
X
	# abuild builds a package again when its files are newer
	find /w/aports -path /w/aports/.git -prune -o -exec touch -h -d 2020-01-01 {} +
fi
mkdir -p /home/b/.config/abuild
# bootstrap.sh looks for the keys in the old place
ln -sfn .config/abuild /home/b/.abuild
echo 'DISTFILES_MIRROR=https://distfiles.alpinelinux.org/distfiles/v3.25' \
    > /home/b/.config/abuild/abuild.conf
chown -R b:b /home/b /w/aports /w/pkgs
su b -c 'abuild-keygen -a -n -q'
cp /home/b/.config/abuild/*.pub /w/pkgs/keys/
cp /w/pkgs/keys/*.pub /etc/apk/keys/
