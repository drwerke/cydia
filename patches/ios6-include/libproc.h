/* SPDX-License-Identifier: GPL-3.0-or-later
 * The iOS SDK has no libproc.h; libSystem of iOS 6 has the functions. Only what htop needs.
 */
#ifndef IOS6_LIBPROC_H
#define IOS6_LIBPROC_H
#include <stdint.h>
#include <sys/param.h>
#include <sys/proc_info.h>
#include <sys/types.h>
#define PROC_PIDPATHINFO_MAXSIZE (4 * MAXPATHLEN)
int proc_pidinfo(int pid, int flavor, uint64_t arg, void *buffer, int buffersize);
int proc_pidpath(int pid, void *buffer, uint32_t buffersize);
#endif
