/*
 * anon PID...: write the private memory of processes that a swap would have to
 * take to the standard output
 */

#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static void
dump(const char *pid)
{
	char path[64], line[512], perm[5], buf[4096], zero[4096] = "";
	unsigned long from, to, inode;
	FILE *maps;
	int mem;

	snprintf(path, sizeof(path), "/proc/%s/maps", pid);
	maps = fopen(path, "r");
	snprintf(path, sizeof(path), "/proc/%s/mem", pid);
	mem = open(path, O_RDONLY);
	if (maps == NULL || mem == -1) {
		perror(path);
		return;
	}
	while (fgets(line, sizeof(line), maps) != NULL) {
		if (sscanf(line, "%lx-%lx %4s %*x %*s %lu", &from, &to, perm,
		    &inode) != 4 || strcmp(perm, "rw-p") != 0)
			continue;
		for (; from < to; from += sizeof(buf)) {
			if (pread(mem, buf, sizeof(buf), from) != sizeof(buf))
				continue;
			/* most of these were never touched */
			if (memcmp(buf, zero, sizeof(buf)) != 0)
				write(1, buf, sizeof(buf));
		}
	}
	close(mem);
	fclose(maps);
}

int
main(int argc, char **argv)
{
	int i;

	for (i = 1; i < argc; i++)
		dump(argv[i]);
	return 0;
}
