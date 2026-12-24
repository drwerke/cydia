/* SPDX-License-Identifier: GPL-3.0-or-later
 * The iOS SDK has no <ar.h>: the format of BSD archives, as used by Darwin, for the archive members of GNU make. */
#ifndef CYDIA_AR_H
#define CYDIA_AR_H
#define ARMAG   "!<arch>\n"
#define SARMAG  8
#define ARFMAG  "`\n"
#define AR_EFMT1 "#1/"          /* long name stored after the header */
struct ar_hdr {
    char ar_name[16];
    char ar_date[12];
    char ar_uid[6];
    char ar_gid[6];
    char ar_mode[8];
    char ar_size[10];
    char ar_fmag[2];
};
#endif
