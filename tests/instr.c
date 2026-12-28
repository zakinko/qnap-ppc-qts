/*
 * instr: which instructions, that some PowerPC have and the 603e does not, stop
 * a program here.  Only fsel may run.
 */

#include <setjmp.h>
#include <signal.h>
#include <stdio.h>

static sigjmp_buf env;

static void
ill(int sig)
{
	siglongjmp(env, 1);
}

#define TRY(name, word)						\
	do {							\
		if (sigsetjmp(env, 1) == 0) {			\
			__asm__ volatile (".long " #word	\
			    : : : "r9", "fr1", "cr0", "memory");\
			printf("INSTR %s runs\n", name);	\
		} else						\
			printf("INSTR %s illegal\n", name);	\
	} while (0)

int
main(void)
{
	signal(SIGILL, ill);
	TRY("fsel", 0xfc21086e);	/* fsel f1,f1,f1,f1 */
	TRY("fsqrt", 0xfc20082c);	/* fsqrt f1,f1 */
	TRY("vor", 0x10000484);		/* vor v0,v0,v0 */
	TRY("isel", 0x7d29481e);	/* isel r9,r9,r9,0 */
	TRY("popcntb", 0x7d2900f4);	/* popcntb r9,r9 */
	return 0;
}
