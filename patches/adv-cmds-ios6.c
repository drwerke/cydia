/* SPDX-License-Identifier: GPL-3.0-or-later
 * realhostname_sa of libutil, which iOS does not have. Used by fingerd to log the peer: the numeric address, since a
 * name from a reverse lookup alone could be chosen by the peer.
 */
#include <libutil.h>
#include <netdb.h>

int realhostname_sa(char *host, size_t hsize, struct sockaddr *addr, int addrlen) {
    if (hsize && getnameinfo(addr, (socklen_t)addrlen, host, (socklen_t)hsize, 0, 0, NI_NUMERICHOST) != 0)
        host[0] = '\0';
    return 2;       /* HOSTNAME_INVALIDADDR: an address, not a checked name */
}
