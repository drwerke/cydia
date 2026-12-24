/* SPDX-License-Identifier: GPL-3.0-or-later
 * 64-bit atomic operations of CPython on armv7 iOS. The 32-bit iOS ABI aligns 64-bit integers to 4 bytes, so clang
 * cannot use ldrexd/strexd for them and calls these functions, which iOS does not have. An object that happens to
 * be 8-byte aligned is handled with the processor instructions (as code does where clang can prove the alignment);
 * the others, which no processor instruction can handle, under one of a few spinlocks chosen by address.
 */
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sched.h>

static uint32_t locks[64];

static uint32_t *lock(const volatile void *p)
{
    uint32_t *l = &locks[((uintptr_t)p >> 3) & 63];
    while (__atomic_exchange_n(l, 1, __ATOMIC_ACQUIRE))
        sched_yield();
    return l;
}

static void unlock(uint32_t *l) { __atomic_store_n(l, 0, __ATOMIC_RELEASE); }

typedef uint64_t __attribute__((aligned(8))) a64;
#define ALIGNED(p) (((uintptr_t)(p) & 7) == 0)

uint64_t load_8(const volatile void *p, int m) __asm__("___atomic_load_8");
void store_8(volatile void *p, uint64_t v, int m) __asm__("___atomic_store_8");
uint64_t exchange_8(volatile void *p, uint64_t v, int m) __asm__("___atomic_exchange_8");
bool cas_8(volatile void *p, void *e, uint64_t v, int s, int f) __asm__("___atomic_compare_exchange_8");
void gload(int n, const volatile void *p, void *r, int m) __asm__("___atomic_load");
void gstore(int n, volatile void *p, void *v, int m) __asm__("___atomic_store");
void gexchange(int n, volatile void *p, void *v, void *r, int m) __asm__("___atomic_exchange");
bool gcas(int n, volatile void *p, void *e, void *v, int s, int f) __asm__("___atomic_compare_exchange");

uint64_t load_8(const volatile void *p, int m)
{
    if (ALIGNED(p))
        return __atomic_load_n((const volatile a64 *)p, __ATOMIC_SEQ_CST);
    uint32_t *l = lock(p);
    uint64_t v;
    memcpy(&v, (const void *)p, 8);
    unlock(l);
    return v;
}

uint64_t exchange_8(volatile void *p, uint64_t v, int m)
{
    if (ALIGNED(p))
        return __atomic_exchange_n((volatile a64 *)p, v, __ATOMIC_SEQ_CST);
    uint32_t *l = lock(p);
    uint64_t old;
    memcpy(&old, (const void *)p, 8);
    memcpy((void *)p, &v, 8);
    unlock(l);
    return old;
}

void store_8(volatile void *p, uint64_t v, int m) { exchange_8(p, v, m); }

bool cas_8(volatile void *p, void *e, uint64_t v, int s, int f)
{
    uint64_t want, old;
    memcpy(&want, e, 8);
    if (ALIGNED(p)) {
        old = want;
        bool ok = __atomic_compare_exchange_n((volatile a64 *)p, &old, v, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);
        memcpy(e, &old, 8);
        return ok;
    }
    uint32_t *l = lock(p);
    memcpy(&old, (const void *)p, 8);
    if (old == want)
        memcpy((void *)p, &v, 8);
    unlock(l);
    memcpy(e, &old, 8);
    return old == want;
}

#define FETCH(name, expr) \
    uint64_t name##_8(volatile void *p, uint64_t v, int m) __asm__("___atomic_fetch_" #name "_8"); \
    uint64_t name##_8(volatile void *p, uint64_t v, int m) \
    { \
        uint64_t old = load_8(p, m); \
        while (!cas_8(p, &old, (expr), m, m)) \
            ; \
        return old; \
    }
FETCH(add, old + v)
FETCH(sub, old - v)
FETCH(and, old & v)
FETCH(or, old | v)

/* the generic forms, used by clang for misaligned objects; only 8 bytes are needed */
void gload(int n, const volatile void *p, void *r, int m) { uint64_t v = load_8(p, m); memcpy(r, &v, 8); }
void gstore(int n, volatile void *p, void *v, int m) { uint64_t x; memcpy(&x, v, 8); store_8(p, x, m); }
void gexchange(int n, volatile void *p, void *v, void *r, int m)
{
    uint64_t x, old;
    memcpy(&x, v, 8);
    old = exchange_8(p, x, m);
    memcpy(r, &old, 8);
}
bool gcas(int n, volatile void *p, void *e, void *v, int s, int f) { uint64_t x; memcpy(&x, v, 8); return cas_8(p, e, x, s, f); }

/* clang turns some loops into calls of memset_pattern16, which the libSystem stub of the 9.3 SDK does not list for
 * armv7: provide it (this file is compiled with -fno-builtin, so the loop below stays a loop). */
__attribute__((visibility("hidden"))) void memset_pattern16(void *b, const void *pattern, size_t len)
{
    unsigned char *d = b;
    const unsigned char *s = pattern;
    for (size_t i = 0; i < len; i++)
        d[i] = s[i & 15];
}
