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

`pic/tspic.c` keeps the serial port of the PIC of the board, for the LEDs, the
beeper and the buttons. It is a program and not a driver, as the kernel has little
room left in the flash. `tests/pic` plays the PIC, on a pty and on the second
serial port of a guest; the `pic` workflow runs both.

The workflows are started by hand: `base`, `extra` and `kernel` leave what they
build in the cache, `test` uses it, `look` shows how far a kernel
comes, and `bundle` keeps the parts of the test for a day to run it at home.

## Licence

BSD, see [LICENSE](LICENSE).
