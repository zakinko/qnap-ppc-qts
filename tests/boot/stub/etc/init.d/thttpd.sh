#!/bin/sh
# in the place of the server of QNAP
case $1 in
start) busybox-extras httpd -p 6000 -h /home/httpd ;;
stop) killall busybox-extras 2>/dev/null; : ;;
esac
