/*
 * Copyright (c) 2026 Showta Ishizaki <zakinko@snowrabbit.org>
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * tspic: the PIC of the TS-101 and the TS-201, which has the LEDs, the beeper
 * and the buttons.  It is on the second serial port, takes commands of one
 * byte, never answers them, and sends a byte for a button.
 *
 *	tspic -d TTY	keep the port, and run EVENT_PROG for the buttons
 *	tspic COMMAND	have a command sent by the one that keeps the port
 */

#define _GNU_SOURCE		/* ppoll, accept4 */
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <syslog.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#include <linux/serial.h>
#include <asm/ioctls.h>

#ifndef SOCK_PATH
#define SOCK_PATH	"/run/tspic.sock"
#endif
#ifndef EVENT_PROG
#define EVENT_PROG	"/etc/pic/event"
#endif

#define SEND_TRIES	50	/* of 20 ms */
#define EVENT_GAP	2	/* seconds between two of the same button */

#define nitems(a)	(sizeof(a) / sizeof((a)[0]))

/*
 * What the firmware 1.2.1 sends.  The letters that reset the machine or cut the
 * power are for the kernel alone, once the disk is quiet.
 */
static const struct command {
	const char	*name;
	uint8_t		 byte;
} commands[] = {
	{ "power-blink",	76 },
	{ "power-on",		77 },
	{ "beep",		80 },
	{ "beep-long",		81 },
	{ "status-red-blink",	84 },
	{ "status-green-blink",	85 },
	{ "status-green",	86 },
	{ "status-red",		87 },
	{ "status-both-blink",	88 },
	{ "status-off",		89 },
};

static struct event {
	const char	*name;
	uint8_t		 byte;
	pid_t		 pid;	/* of its program, or 0 */
	time_t		 next;	/* not again before this */
} events[] = {
	{ "power",	0x40,	0, 0 },
	{ "copy",	'h',	0, 0 },
	{ "reset",	'j',	0, 0 },
};

/* What PARMRK makes of the input: FF FF is FF, FF 00 x is a damaged x */
struct parser {
	enum { P_PLAIN, P_MARK, P_DAMAGED } state;
};

static volatile sig_atomic_t	stop;

static int
parse(struct parser *p, uint8_t c)
{

	switch (p->state) {
	case P_PLAIN:
		if (c != 0xff)
			return c;
		p->state = P_MARK;
		return -1;
	case P_MARK:
		p->state = c == 0 ? P_DAMAGED : P_PLAIN;
		return c == 0 ? -1 : c;
	case P_DAMAGED:
	default:
		p->state = P_PLAIN;
		return -1;
	}
}

static const struct command *
command_byte(uint8_t byte)
{
	size_t i;

	for (i = 0; i < nitems(commands); i++)
		if (commands[i].byte == byte)
			return &commands[i];
	return NULL;
}

static time_t
now(void)
{
	struct timespec ts;

	(void)clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec;
}

static void
event_run(struct event *e)
{
	sigset_t none;
	time_t t = now();

	if (e->pid != 0 || t < e->next)
		return;
	e->next = t + EVENT_GAP;
	syslog(LOG_NOTICE, "button %s", e->name);
	e->pid = fork();
	if (e->pid == -1) {
		syslog(LOG_ERR, "fork: %m");
		e->pid = 0;
	}
	if (e->pid != 0)
		return;
	(void)setsid();
	(void)signal(SIGTERM, SIG_DFL);
	(void)signal(SIGINT, SIG_DFL);
	(void)signal(SIGPIPE, SIG_DFL);
	(void)sigemptyset(&none);
	(void)sigprocmask(SIG_SETMASK, &none, NULL);
	(void)execl(EVENT_PROG, EVENT_PROG, e->name, (char *)NULL);
	syslog(LOG_ERR, "%s: %m", EVENT_PROG);
	_exit(127);
}

/* Returns whether a program is still there. */
static int
events_reap(void)
{
	size_t i;
	int busy = 0;

	for (i = 0; i < nitems(events); i++) {
		if (events[i].pid == 0)
			continue;
		if (waitpid(events[i].pid, NULL, WNOHANG) == 0)
			busy = 1;
		else
			events[i].pid = 0;
	}
	return busy;
}

static void
event_byte(uint8_t c)
{
	size_t i;

	for (i = 0; i < nitems(events); i++)
		if (events[i].byte == c)
			event_run(&events[i]);
}

static int
tty_open(const char *path)
{
	struct termios t;
	int fd;

	/* not blocking: a port without a carrier must not hold the open */
	fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC);
	if (fd == -1)
		return -1;
	if (tcgetattr(fd, &t) == -1)
		goto bad;
	cfmakeraw(&t);
	/* a break or a wrong stop bit gets a mark, and not the look of a byte */
	t.c_iflag &= ~(tcflag_t)(IGNBRK | IGNPAR | IXON | IXOFF);
	t.c_iflag |= PARMRK | INPCK;
	t.c_cflag &= ~(tcflag_t)(CSIZE | CSTOPB | PARENB | CRTSCTS | HUPCL);
	t.c_cflag |= CS8 | CREAD | CLOCAL;
	t.c_cc[VMIN] = 1;
	t.c_cc[VTIME] = 0;
	if (cfsetispeed(&t, B19200) == -1 || cfsetospeed(&t, B19200) == -1 ||
	    tcsetattr(fd, TCSANOW, &t) == -1 || ioctl(fd, TIOCEXCL) == -1 ||
	    tcflush(fd, TCIOFLUSH) == -1)
		goto bad;
	return fd;
bad:
	(void)close(fd);
	return -1;
}

/* Whether everything has left the port, as far as the driver can tell. */
static int
tty_empty(int fd)
{
	unsigned int lsr;
	int n;

	if (ioctl(fd, TIOCOUTQ, &n) == -1 || n != 0)
		return 0;
	if (ioctl(fd, TIOCSERGETLSR, &lsr) == -1)
		return errno == ENOTTY || errno == EINVAL;
	return (lsr & TIOCSER_TEMT) != 0;
}

static int
tty_send(int fd, uint8_t byte)
{
	static const struct timespec tick = { 0, 20 * 1000 * 1000 };
	int i;

	if (write(fd, &byte, 1) != 1)
		return -1;
	for (i = 0; i < SEND_TRIES; i++) {
		if (tty_empty(fd))
			return 0;
		(void)nanosleep(&tick, NULL);
	}
	/* a beep that comes minutes late is worse than none */
	(void)tcflush(fd, TCOFLUSH);
	return -1;
}

/* Returns -1 when the port is gone. */
static int
tty_read(int fd, struct parser *p)
{
	uint8_t buf[64];
	ssize_t i, n;
	int c;

	n = read(fd, buf, sizeof(buf));
	if (n == -1)
		return errno == EAGAIN || errno == EINTR ? 0 : -1;
	if (n == 0)
		return -1;
	for (i = 0; i < n; i++)
		if ((c = parse(p, buf[i])) != -1)
			event_byte((uint8_t)c);
	return 0;
}

static int
sock_open(struct sockaddr_un *sun)
{
	struct timeval tv = { 3, 0 };
	int s;

	memset(sun, 0, sizeof(*sun));
	sun->sun_family = AF_UNIX;
	(void)snprintf(sun->sun_path, sizeof(sun->sun_path), "%s", SOCK_PATH);
	s = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
	if (s != -1)
		(void)setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	return s;
}

static int
sock_listen(void)
{
	struct sockaddr_un sun;
	mode_t mask;
	int r, s;

	if ((s = sock_open(&sun)) == -1)
		return -1;
	if (connect(s, (struct sockaddr *)&sun, sizeof(sun)) == 0) {
		(void)close(s);
		errno = EALREADY;
		return -1;
	}
	(void)unlink(SOCK_PATH);
	mask = umask(077);
	r = bind(s, (struct sockaddr *)&sun, sizeof(sun));
	(void)umask(mask);
	if (r == -1 || listen(s, 4) == -1 ||
	    fcntl(s, F_SETFL, O_NONBLOCK) == -1) {
		(void)close(s);
		return -1;
	}
	return s;
}

/* One request: a command byte, and back a zero when it went out. */
static void
serve(int l, int tty)
{
	const struct command *cmd;
	struct timeval tv = { 1, 0 };
	uint8_t c, r = 1;
	int s;

	if ((s = accept4(l, NULL, NULL, SOCK_CLOEXEC)) == -1)
		return;
	(void)setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	if (recv(s, &c, 1, 0) == 1 && (cmd = command_byte(c)) != NULL) {
		if (tty_send(tty, c) == 0)
			r = 0;
		else
			syslog(LOG_ERR, "%s did not go out", cmd->name);
	}
	(void)send(s, &r, 1, MSG_NOSIGNAL | MSG_DONTWAIT);
	(void)close(s);
}

static void
on_signal(int sig)
{

	(void)sig;
	stop = 1;
}

static int
daemon_run(const char *path)
{
	struct parser p = { P_PLAIN };
	struct timespec second = { 1, 0 };
	struct pollfd pfd[2];
	sigset_t block, old;
	int busy, error = 0;

	openlog("tspic", LOG_PERROR | LOG_PID, LOG_DAEMON);
	if ((pfd[0].fd = tty_open(path)) == -1) {
		syslog(LOG_ERR, "%s: %m", path);
		return 1;
	}
	if ((pfd[1].fd = sock_listen()) == -1) {
		syslog(LOG_ERR, "%s: %m", SOCK_PATH);
		return 1;
	}
	pfd[0].events = pfd[1].events = POLLIN;
	(void)signal(SIGTERM, on_signal);
	(void)signal(SIGINT, on_signal);
	(void)signal(SIGPIPE, SIG_IGN);
	/* they come in while ppoll waits, and so none is missed before it */
	(void)sigemptyset(&block);
	(void)sigaddset(&block, SIGTERM);
	(void)sigaddset(&block, SIGINT);
	(void)sigprocmask(SIG_BLOCK, &block, &old);

	while (!stop && !error) {
		busy = events_reap();
		pfd[0].revents = pfd[1].revents = 0;
		if (ppoll(pfd, 2, busy ? &second : NULL, &old) == -1) {
			error = errno != EINTR;
			continue;
		}
		if (pfd[0].revents != 0 && tty_read(pfd[0].fd, &p) == -1) {
			syslog(LOG_ERR, "%s: the port is gone", path);
			error = 1;
		}
		if (pfd[1].revents != 0)
			serve(pfd[1].fd, pfd[0].fd);
	}
	(void)unlink(SOCK_PATH);
	return error;
}

static int
usage(void)
{
	size_t i;

	(void)fprintf(stderr, "usage: tspic -d TTY | COMMAND\n");
	for (i = 0; i < nitems(commands); i++)
		(void)fprintf(stderr, "\t%s\n", commands[i].name);
	return 2;
}

static int
client_run(const char *name)
{
	struct sockaddr_un sun;
	uint8_t r;
	size_t i;
	int s;

	for (i = 0; i < nitems(commands); i++)
		if (strcmp(commands[i].name, name) == 0)
			break;
	if (i == nitems(commands))
		return usage();
	if ((s = sock_open(&sun)) == -1 ||
	    connect(s, (struct sockaddr *)&sun, sizeof(sun)) == -1) {
		(void)fprintf(stderr, "tspic: %s: %s\n", SOCK_PATH,
		    strerror(errno));
		return 1;
	}
	if (send(s, &commands[i].byte, 1, MSG_NOSIGNAL) != 1 ||
	    recv(s, &r, 1, 0) != 1 || r != 0) {
		(void)fprintf(stderr, "tspic: %s did not go out\n", name);
		return 1;
	}
	return 0;
}

#ifndef TSPIC_TEST
int
main(int argc, char *argv[])
{

	if (argc == 3 && strcmp(argv[1], "-d") == 0)
		return daemon_run(argv[2]);
	if (argc == 2)
		return client_run(argv[1]);
	return usage();
}
#endif
