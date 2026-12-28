#!/bin/sh
#
# look.sh: where the kernel is when nothing comes out of the serial port: what
# it asked of the firmware, the registers, and the log it has in its memory.

set -eu
apk add -q qemu-system-ppc binutils
V=/w/vm
K=/w/kernel/vm
if [ ! -e $V/ird.xz ]; then
	mkdir -p $V
	echo none > $V/ird.xz
fi
for m in 64; do
	echo "=== $m MB"
	{
		sleep 60
		echo info registers
		sleep 5
		echo info registers
		echo pmemsave 0 $((m * 1048576)) \"/w/mem\"
		sleep 5
		echo quit
	} | timeout 120 qemu-system-ppc -M pegasos2 -cpu "${CPU:-750cxe_v3.1b}" \
	    -m $m -display none -serial file:/w/look.log -monitor stdio \
	    -no-reboot -kernel $K/zImage.chrp -initrd $V/ird.xz \
	    -append "console=ttyS0 panic=1 t=hello" \
	    -d guest_errors,unimp,int -trace 'vof_*' -D /w/trace > /w/regs 2>&1 || true
	tr -d '\r' < /w/look.log | tail -n 90
	echo "--- registers"
	grep -aE 'NIP|LR |SRR0|DAR|GPR00|MSR' /w/regs || cat /w/regs
	echo "--- firmware"
	wc -l < /w/trace
	grep -v 'claim\|avail\|prop\|hypercall' /w/trace | uniq | tail -n 60 | cut -c1-200
	# the functions that the return addresses are in
	{
		sed -n 's/.*LR \([0-9a-f]*\).*/\1/p' /w/regs
		sed -n 's/^Raise exception at 0*\(c[0-9a-f]*\) .*/\1/p' /w/trace | tail -n 20
	} | sort -u | while read -r a; do
		awk -v a="$a" '$1 <= a { l = $0 } $1 > a { print a, "is in", l; exit }' \
		    $K/System.map
	done
	echo "--- memory"
	[ ! -e /w/mem ] || strings -n 12 /w/mem | grep -A 60 'Linux version 6.*#1' | cut -c1-160 || true
	rm -f /w/mem /w/trace
done
