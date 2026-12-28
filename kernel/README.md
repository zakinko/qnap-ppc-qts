# Linux for the TS-101 and the TS-201

The files in `src/` and `patches/` are for the Linux kernel and are under the
GPL, version 2, as their first lines say. The rest of this repository is BSD.

`common.config` is what both kernels have. `ts101.config` adds the board,
`vm.config` a machine that QEMU has (pegasos2), with the same SATA driver.

Nothing in here has run on a TS-101 yet. The addresses are those of
NetBSD/sandpoint and of the MPC8241 boards that Linux has already.
