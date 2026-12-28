// SPDX-License-Identifier: GPL-2.0-only
/*
 * QNAP TS-100, TS-101 and TS-201 (MPC8241)
 *
 * Based on storcenter.c by Oyvind Repvik, Andy Wilcox and Jon Loeliger.
 *
 * A PIC on the second serial port of the MPC8241 has the power, the buttons,
 * the buzzer and the status LED.  It takes commands of one letter.
 */

#include <linux/delay.h>
#include <linux/of_address.h>
#include <linux/of_platform.h>
#include <linux/pci.h>
#include <linux/reboot.h>
#include <linux/serial_reg.h>

#include <asm/io.h>
#include <asm/mpic.h>
#include <asm/pci-bridge.h>
#include <asm/time.h>

#include "mpc10x.h"

#define PIC_BAUD	19200
#define PIC_BEEP	'P'
#define PIC_RESET	'f'
#define PIC_POWEROFF	'A'

static void __iomem *pic_uart;
static u32 pic_clock;

static const struct of_device_id qnapts_of_bus[] __initconst = {
	{ .type = "soc", },
	{ .compatible = "simple-bus", },
	{},
};

/* The registers are mapped here: reset and power off cannot sleep. */
static int __init qnapts_device_probe(void)
{
	struct device_node *np;

	of_platform_bus_probe(NULL, qnapts_of_bus, NULL);

	np = of_find_node_by_path("serial1");
	if (np) {
		of_property_read_u32(np, "clock-frequency", &pic_clock);
		pic_uart = of_iomap(np, 0);
		of_node_put(np);
	}
	return 0;
}
machine_device_initcall(qnapts, qnapts_device_probe);

static void qnapts_pic_send(char c)
{
	int i;

	for (i = 0; i < 10000; i++) {
		if (in_8(pic_uart + UART_LSR) & UART_LSR_THRE)
			break;
		udelay(1);
	}
	out_8(pic_uart + UART_TX, c);
}

static void __noreturn qnapts_pic_end(char c)
{
	u32 quot = DIV_ROUND_CLOSEST(pic_clock, 16 * PIC_BAUD);

	local_irq_disable();
	if (pic_uart && quot) {
		out_8(pic_uart + UART_IER, 0);
		out_8(pic_uart + UART_LCR, UART_LCR_WLEN8 | UART_LCR_DLAB);
		out_8(pic_uart + UART_DLL, quot & 0xff);
		out_8(pic_uart + UART_DLM, quot >> 8);
		out_8(pic_uart + UART_LCR, UART_LCR_WLEN8);
		qnapts_pic_send(PIC_BEEP);
		qnapts_pic_send(c);
	}
	for (;;)
		;
}

static void __noreturn qnapts_restart(char *cmd)
{
	qnapts_pic_end(PIC_RESET);
}

static void qnapts_power_off(void)
{
	qnapts_pic_end(PIC_POWEROFF);
}

static void __init qnapts_setup_pci(void)
{
	struct pci_controller *hose;
	struct device_node *np;

	for_each_compatible_node(np, "pci", "mpc10x-pci") {
		hose = pcibios_alloc_controller(np);
		if (!hose) {
			of_node_put(np);
			return;
		}
		hose->first_busno = 0;
		hose->last_busno = 0xff;
		setup_indirect_pci(hose, MPC10X_MAPB_CNFG_ADDR,
				   MPC10X_MAPB_CNFG_DATA, 0);
		pci_process_bridge_OF_ranges(hose, np, 1);
	}
}

/*
 * 16 interrupts from outside, of which the board uses four, and then those of
 * the MPC8241 itself.
 */
static void __init qnapts_init_IRQ(void)
{
	struct mpic *mpic;

	mpic = mpic_alloc(NULL, 0, 0, 16, 0, " OpenPIC  ");
	BUG_ON(!mpic);
	mpic_assign_isu(mpic, 0, mpic->paddr + 0x10200);
	mpic_assign_isu(mpic, 1, mpic->paddr + 0x11000);
	mpic_init(mpic);
}

static int __init qnapts_probe(void)
{
	pm_power_off = qnapts_power_off;
	return 1;
}

define_machine(qnapts) {
	.name		= "QNAP TS-101",
	.compatible	= "qnap,ts101",
	.probe		= qnapts_probe,
	.discover_phbs	= qnapts_setup_pci,
	.init_IRQ	= qnapts_init_IRQ,
	.get_irq	= mpic_get_irq,
	.restart	= qnapts_restart,
};
