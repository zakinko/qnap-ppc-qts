#!/bin/sh
# plant.sh: in the guest: put the word that audit.py looks for where no page
# has to look
w=Zq7-must-not-be-seen
mkdir -p /share/HDA_DATA/Secret /etc/logs
for f in /etc/config/mark /etc/logs/mark /var/log/mark /tmp/mark /run/mark \
    /mnt/HDA_ROOT/mark /share/HDA_DATA/Secret/mark /share/HDA_DATA/mark; do
	echo $w > $f
done
echo "$w = $w" >> /etc/config/uLinux.conf
