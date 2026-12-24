/* SPDX-License-Identifier: GPL-3.0-or-later
 * Stands in for a header the iOS SDK does not have; only what adv_cmds needs from it.
 */
/* the shared region of ps: a size of 0 leaves the virtual size of a process as the kernel gives it */
#define GLOBAL_SHARED_TEXT_SEGMENT 0x30000000
#define SHARED_TEXT_REGION_SIZE 0
#define SHARED_DATA_REGION_SIZE 0
