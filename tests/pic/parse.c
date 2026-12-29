/*
 * parse.c: what PARMRK makes of the input, against the rules written down a
 * second time, and no byte more or less than the three buttons starts anything
 */
#define TSPIC_TEST
#include "../../pic/tspic.c"

#include <assert.h>

int
main(void)
{
	struct parser p = { P_PLAIN };
	uint8_t in[3 * 4096];
	int want[4096], n = 0, m = 0, c, i, k;

	(void)daemon_run;
	(void)client_run;
	srandom(1);
	while (m < 4096) {
		c = (int)(random() & 0xff);
		k = (int)(random() % 3);
		if (k == 0) {			/* damaged */
			in[n++] = 0xff;
			in[n++] = 0;
			in[n++] = (uint8_t)c;
			want[m++] = -1;
		} else {
			if (c == 0xff)
				in[n++] = 0xff;
			in[n++] = (uint8_t)c;
			want[m++] = c;
		}
	}
	for (i = 0, k = 0; i < n; i++) {
		while (k < m && want[k] == -1)
			k++;
		if ((c = parse(&p, in[i])) != -1) {
			assert(k < m);
			assert(c == want[k]);
			k++;
		}
	}
	while (k < m && want[k] == -1)
		k++;
	assert(k == m);
	for (i = 0, k = 0; i < 256; i++)
		if (command_byte((uint8_t)i) != NULL)
			k++;
	assert(k == (int)nitems(commands));
	assert(command_byte('A') == NULL && command_byte('f') == NULL);
	puts("ok parse");
	return 0;
}
