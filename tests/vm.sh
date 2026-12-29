#!/bin/sh
#
# vm.sh TEST...: start the kernel and the root for ppc in QEMU, with 64 MB, and
# be the client of the SMB servers.  The machine is a pegasos2, for want of an
# MPC8241 in QEMU, and the CPU is a 750: its firmware is called with sc 1, and
# QEMU has that for the 7xx and the 74xx but not for the 603e.  What a 603e can
# run is seen in image.sh.

set -eu
apk add -q qemu-system-ppc samba-client coreutils
V=/w/vm
K=/w/kernel/vm/zImage.chrp
fail=0
mkdir -p /w/down
cat > /w/auth <<A
username = nas
password = $(cat $V/password)
A
chmod 600 /w/auth
smb()
{
	timeout 150 smbclient //127.0.0.1/share -p 4450 -A /w/auth -m SMB3_11 \
	    -t 60 "$@"
}
bad() { echo "NOT OK $*"; fail=1; }
# transfer NAME: copy a file there and back, with names in other scripts
transfer()
{
	head -c 8388608 /dev/urandom > /w/up
	: > /w/empty
	for e in sign encrypt; do
		s=$(date +%s)
		smb --client-protection=$e -c "put /w/up f-$e; get f-$e /w/down/$e;
put /w/up テスト-$e; put /w/up 😀-$e; ls" > /w/smb.out 2>&1 ||
		    { cat /w/smb.out; bad "$1 $e"; }
		if cmp /w/up /w/down/$e; then
			echo "ok $1 $e $(($(date +%s) - s))s"
		else
			bad "$1 $e differs"
		fi
		if grep -q "テスト-$e " /w/smb.out && grep -q "😀-$e " /w/smb.out; then
			echo "ok $1 names $e"
		else
			cat /w/smb.out
			bad "$1 names"
		fi
	done
	# a wrong password has to fail
	if smbclient //127.0.0.1/share -p 4450 -U nas%wrong -m SMB3_11 -c ls \
	    > /w/smb.out 2>&1; then
		bad "$1 takes a wrong password"
	else
		echo "ok $1 refuses a wrong password: $(tail -n 1 /w/smb.out)"
	fi
	# hold a connection while the guest measures
	{ echo "put /w/empty hold"; sleep 25; echo ls; } | smb > /w/smb.out 2>&1 || true
	smb -c "put /w/empty end" > /w/smb.out 2>&1 ||
	    { cat /w/smb.out; bad "$1 end"; }
}
for t; do
	i=$V/ird.xz
	x=
	[ $t != ram ] || i=$V/ram.xz
	[ $t != speed ] || x="-icount shift=2,sleep=off"
	log=$V/$t.log
	timeout 900 qemu-system-ppc -M pegasos2 -cpu "${CPU:-750cxe_v3.1b}" -m 64 \
	    -display none -serial file:$log -monitor none -no-reboot \
	    -kernel $K -initrd $i -append "console=ttyS0 panic=1 loglevel=4 t=$t" \
	    -device sii3112,id=sata \
	    -drive if=none,id=d0,format=raw,file=$V/disk.img \
	    -device ide-hd,drive=d0,bus=sata.0 \
	    -device e1000,netdev=n0 \
	    -netdev user,id=n0,hostfwd=tcp:127.0.0.1:4450-:445 $x &
	q=$!
	n=0
	served=
	while kill -0 $q 2>/dev/null && [ $n -lt 800 ]; do
		if [ -z "$served" ] && grep -q "^READY $t" $log 2>/dev/null; then
			served=1
			transfer $t
		fi
		if grep -q "^END $t" $log 2>/dev/null; then
			sleep 2
			break
		fi
		sleep 1
		n=$((n + 1))
		# nothing came up at all
		if [ $n = 60 ] && ! grep -q "^BOOT" $log; then break; fi
	done
	kill $q 2>/dev/null || true
	wait $q 2>/dev/null || true
	echo "=== $t"
	if grep -q "^END $t" $log; then
		tr -d '\r' < $log | grep -v '^KERNEL <4>\(GPR\|\[c\|NIP\|REGS\|MSR\|DAR\|Code\|CPU\|Taint\|Hardw\|Modules\|Call\|---\|$\)' |
		    grep -E '^(BOOT|MEM|PSS|END|INSTR|LOG|KERNEL|ZRAM|SPEED|cpu|platform|machine|SHA2|OpenSSL|BusyBox|Dropbear|READY)|Memory:|sata_sil|BUG|WARNING|Oops|Unable|segfault|ksmbd:' || true
	else
		bad "$t did not end"
		tr -d '\r' < $log | tail -n 80
	fi
done
exit $fail
