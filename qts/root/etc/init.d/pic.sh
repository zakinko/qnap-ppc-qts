#!/bin/sh
#
# pic.sh start|stop: the LEDs, the beeper and the buttons
P=/run/tspic.pid
case $1 in
start)
	start-stop-daemon -S -b -m -p $P -x /usr/sbin/tspic -- -d "${PIC_TTY:-/dev/ttyS1}"
	n=0
	until tspic power-on 2>/dev/null; do
		n=$((n + 1))
		[ $n -lt 5 ] || { echo "pic: no answer from tspic" >&2; exit 1; }
		sleep 1
	done
	tspic beep-long
	;;
stop)
	# as rcK of 1.2.1 does; the kernel cuts the power later by itself
	tspic beep
	tspic status-off
	tspic power-blink
	start-stop-daemon -K -p $P -x /usr/sbin/tspic
	rm -f $P
	;;
*)
	echo "usage: $0 start|stop" >&2
	exit 2
	;;
esac
