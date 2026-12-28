#!/bin/sh
#
# scan.sh DIRECTORY...: programs and libraries with instructions that the 603e
# does not have.  To have them is no error where the program asks the kernel
# first, as OpenSSL does.

for f in $(find "$@" -type f \( -perm -100 -o -name '*.so*' \)); do
	[ "$(head -c 4 "$f" | tail -c 3)" = ELF ] || continue
	powerpc-alpine-linux-musl-objdump -d -M 7450,power8 "$f" 2>/dev/null |
	    awk -v f="$f" -F '\t' '
	$3 ~ /^(fsqrts?|fre|frsqrtes|isel[a-z]*|popcnt[bwd]|lbarx|lharx|ldarx|stdcx\.|ld|ldu|ldx|std|stdu|stdx|v[a-z0-9]+|lvx[l]?|stvx[l]?|lvs[lr]|xx[a-z0-9]+|lxv[a-z0-9]*|stxv[a-z0-9]*|mfocrf|mtocrf|fri[mnpz]|cmpb|dcbzl)( |$)/ {
		split($3, a, " "); n[a[1]]++ }
	END { s = ""; for (i in n) s = s " " i ":" n[i]; if (s) print "SCAN " f s }'
done
