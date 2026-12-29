#!/bin/sh
#
# build.sh SYSROOT OUT: tspic for ppc, with the toolchain of base.sh
set -eu
T=powerpc-alpine-linux-musl
mkdir -p "${2%/*}"
$T-gcc --sysroot="$1" -std=c11 -Os -Wall -Wextra -Wconversion -Wshadow -Werror \
    -fstack-protector-strong -fstack-clash-protection -D_FORTIFY_SOURCE=2 \
    -fPIE -pie -Wl,-z,relro,-z,now -Wl,--as-needed \
    -o "$2" "$(dirname "$0")/tspic.c"
$T-size "$2"
$T-strip "$2"
ls -l "$2"
