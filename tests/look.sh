#!/bin/sh
#
# look.sh: where the kernel is when nothing comes out of the serial port: what
# it asked of the firmware, the registers, and the log it has in its memory.

set -eu
apk add -q qemu-system-ppc binutils
V=/w/vm
for m in 64 256; do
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
	    -no-reboot -kernel /w/kernel/vm/zImage.chrp -initrd $V/ird.xz \
	    -append "console=ttyS0 panic=1 t=hello" \
	    -d guest_errors,unimp -trace 'vof_*' -D /w/trace > /w/regs 2>&1 || true
	tr -d '\r' < /w/look.log | tail -n 40
	echo "--- registers"
	grep -aE 'NIP|LR |SRR0|DAR|GPR00|MSR' /w/regs || cat /w/regs
	echo "--- firmware"
	wc -l < /w/trace
	head -n 60 /w/trace | cut -c1-200
	echo ...
	tail -n 60 /w/trace | cut -c1-200
	echo "--- memory"
	[ ! -e /w/mem ] || strings -n 12 /w/mem | grep -n -m1 -A 80 '^Linux version' | cut -c1-160 || true
	rm -f /w/mem /w/trace
done
