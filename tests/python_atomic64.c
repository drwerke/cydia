/* SPDX-License-Identifier: GPL-3.0-or-later
 * Threads hammer 64-bit counters through tools/python_atomic64.c, one aligned to 8 bytes and one only to 4. */
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

uint64_t fetch_add(volatile void *p, uint64_t v, int m) __asm__("___atomic_fetch_add_8");
bool cas(volatile void *p, void *e, uint64_t v, int s, int f) __asm__("___atomic_compare_exchange_8");
uint64_t load(const volatile void *p, int m) __asm__("___atomic_load_8");

static _Alignas(8) unsigned char aligned[8], space[16];

static void *work(void *p)
{
    for (int i = 0; i < 100000; i++) {
        fetch_add(p, 0x100000001ULL, 5);
        uint64_t old = load(p, 5);
        while (!cas(p, &old, old + 1, 5, 5))
            ;
    }
    return 0;
}

int main(void)
{
    void *counters[] = {aligned, space + 4};
    for (int c = 0; c < 2; c++) {
        pthread_t t[8];
        for (int i = 0; i < 8; i++)
            pthread_create(&t[i], 0, work, counters[c]);
        for (int i = 0; i < 8; i++)
            pthread_join(t[i], 0);
        uint64_t v = load(counters[c], 5);
        printf("%llx\n", (unsigned long long)v);
        if (v != 800000ULL * 0x100000001ULL + 800000)
            return 1;
    }
    return 0;
}
