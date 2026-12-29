#!/bin/sh
#
# look.sh: where the kernel is when it does not start in QEMU, or gets no
# answer from a device: its messages, what it asked of the firmware, the
# registers, and the way of the interrupts.

set -eu
apk add -q qemu-system-ppc binutils
qemu-system-ppc --version | head -n 1
K=/w/kernel/vm
echo none > /w/look.ird
truncate -s 16M /w/look.img
{
	sleep "45"
	echo info registers
	echo info pic
	echo info mtree -f
	echo pmemsave 0 0x4000000 \"/w/mem\"
	sleep 5
	echo quit
} | timeout 120 qemu-system-ppc -M pegasos2 -cpu "${CPU:-750cxe_v3.1b}" -m 64 \
    -display none -serial file:/w/look.log -monitor stdio -no-reboot \
    -kernel $K/zImage.chrp -initrd /w/look.ird -append "console=ttyS0" \
    -device sii3112,id=sata -drive if=none,id=d0,format=raw,file=/w/look.img \
    -device ide-hd,drive=d0,bus=sata.0 \
    -device e1000,netdev=n0 -netdev user,id=n0 \
    -d guest_errors,unimp -trace 'vof_*' -trace 'pic_*' -trace 'mv64361_*' \
    -trace 'sii3112_*' -trace 'via_isa*' -D /w/trace > /w/regs 2>&1 || true
echo "--- messages"
tr -d '\r' < /w/look.log | tail -n 60
echo "--- registers"
grep -aE "^ *00000000fe0000[0-9a-f]*-" /w/regs | sort -u || true
grep -aE 'NIP|LR |SRR0|DAR|GPR00|MSR|pic|irr' /w/regs || cat /w/regs
sed -n 's/.*LR \([0-9a-f]*\).*/\1/p' /w/regs | sort -u | while read -r a; do
	awk -v a="$a" '$1 <= a { l = $0 } $1 > a { print a, "is in", l; exit }' \
	    $K/System.map
done
if [ ! -s /w/look.log ]; then
	echo "--- memory"
	strings -n 12 /w/mem | grep -A 60 'Linux version 6.*#1' | cut -c1-160 || true
	echo "--- firmware"
	grep vof_ /w/trace | grep -v 'claim\|avail\|prop' | uniq | tail -n 60 | cut -c1-200
else
	echo "--- interrupts"
	n=$(grep -n -m1 'sii3112_set_irq channel 0 level 1' /w/trace | cut -d: -f1)
	grep -n 'pic_ioport\|pic_interrupt' /w/trace | head -n 70
	echo "... the first of the disk is at line $n"
	tail -n "+$((${n:-60} - 50))" /w/trace | grep 'pic_\|via\|set_irq' | grep -v 'irq 4 level 0' | head -n 60
fi
rm -f /w/mem /w/trace /w/look.img
