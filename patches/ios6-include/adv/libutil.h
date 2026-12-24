/* SPDX-License-Identifier: GPL-3.0-or-later
 * Stands in for a header the iOS SDK does not have; only what adv_cmds needs from it.
 */
#include <sys/socket.h>
#include <sys/types.h>
int realhostname_sa(char *host, size_t hsize, struct sockaddr *addr, int addrlen);
