# qnap-ppc-qts

QTS with Alpine Linux (musl) in place of its base system, for QNAP models with
a 32-bit PowerPC CPU (Freescale MPC8241). It is not a QNAP product, and QNAP has nothing to do with it.
The architectures are named as Alpine names them.

This is work in progress. There is nothing to install yet.

What all architectures share (the patches for musl and gcompat, the scripts that
put the image together, the tests) is in
[qts-alpine-ci](https://github.com/zakinko/qts-alpine-ci). This repository is for
what only these models need.

No file of QNAP, no image and no key is in here, and nothing of QNAP is
downloaded: QNAP offers no firmware for these models any more. The scripts in
`qts/` work on the firmware that the owner of a NAS has.

## Models

| Model | Memory |
|---|---|
| TS-101 | 64 MB |
| TS-201 | 128 MB |

Neither has been tried on the real machine yet.

## What is there

Alpine has no packages for this architecture, so `ci/` builds a small base from
its sources: musl, busybox, dropbear and OpenSSL, and for a comparison Samba and
ksmbd-tools. `kernel/` has Linux 6.18 with a board and a device tree for the
TS-101. It fits the 2 MB that U-Boot starts it from.

QEMU has no MPC8241. The tests start the same choice of kernel on a pegasos2 with
64 MB, measure the memory, and use the SMB servers from outside. The programs of
the base also run on the 603e of qemu-ppc, and all of them are searched for
instructions that a 603e does not have.

`qts/compose.sh` puts the management pages of firmware 1.2.1 on that base. Its
programs are for uClibc 0.9.27 and keep their own libraries in `/usr/lib/qts`.
Samba, Apache, ProFTPD and the download and multimedia programs are left out.
SMB is ksmbd: the users and shares made in the pages are written over to it, SMB1
and guests are refused, and a user with an empty password is locked. A check in
front of every CGI wants a login and refuses the characters that the old programs
hand to a shell. In a guest with 64 MB the login, the users and the shares work.
The file manager is left out: it let every user read the files of every share.
The pages of the disks only show them: their buttons took the volume away and forgot
the shares, and a disk is made by `nas-setup` instead. For the same reason the pages
do not reset the settings, and they do not save them to a file either.

`pic/tspic.c` keeps the serial port of the PIC of the board, for the LEDs, the
beeper and the buttons. It is a program and not a driver, as the kernel has little
room left in the flash. `tests/pic` plays the PIC, on a pty and on the second
serial port of a guest; the `pic` workflow runs both.

## Start, stop and rescue

The flash holds the kernel and a small initrd, and U-Boot is not touched. The
initrd starts `root.sqsh` from the first partition of the disk when its SHA-256 is
the one that was installed, or else `root.old.sqsh`. Then come ssh, the volume,
the pages, SMB and the PIC. ssh waits for none of the others, and a step that
fails or hangs does not keep the next from its start; `/run/rc.state` says how
each went. Without the volume SMB does not start. On the way down the order is
the other one, and the file systems are unmounted before the power goes off.

Without a disk, or without a root that is whole, the initrd stays and is a small
system with ssh, `e2fsck` and what makes a new disk. There is no password in it
and no login without one: `boot/initrd.sh` puts the public key of the owner into
the initrd, and a host key, and makes no initrd without them. So the initrd of
each owner is his own, and it is not to be given to others.

```
dropbearkey -t ed25519 -f keys/hostkey        # keys/authorized_keys is yours
sh boot/initrd.sh ROOT E2FS keys ird.xz MODULES

ssh root@nas nas-setup /dev/sda ERASE         # refuses a disk that is not empty
ssh root@nas nas-install $(sha256sum < root.sqsh | cut -c1-64) < root.sqsh
ssh root@nas reboot
ssh administrator@nas nas-password administrator   # and the password on a line
```

The address comes from DHCP, or is 169.254.100.100 when nobody answers.

`tests/boot` goes this way in a guest with programs of its own in the place of
those of QNAP, and then breaks the volume, the root and the partition table.
`tests/qts` does the same with the real pages, and is for the machine of the
owner. `tests/web` asks for everything that the server could give, as nobody, as
a user and as the administrator; see [its README](tests/web/README.md).

## Workflows

`web` runs when the check in front of the pages or its tests change: it takes a
minute and builds nothing. The others are started by hand: `base`, `extra` and `kernel` leave what they
build in the cache, `test` uses it, `look` shows how far a kernel
comes, `boot` runs `tests/boot`, and `bundle` keeps the parts of the test for a day to run it at home.

## Licence

BSD, see [LICENSE](LICENSE).
