/* SPDX-License-Identifier: GPL-3.0-or-later
 * Test of libssl.3 and libcrypto.3 on the device, before anything else is made to depend on them.
 * Every line that does not start with '#' must be identical to the same program run on a PC (expected.txt):
 * digests, ciphers, signatures and key exchanges with fixed keys, TLS handshakes with certificate checks.
 * Exit status 0 when no check failed. Meant to take less than 30 seconds on an iPhone 3GS. */
#include <openssl/bn.h>
#include <openssl/cms.h>
#include <openssl/core_names.h>
#include <openssl/err.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/kdf.h>
#include <openssl/param_build.h>
#include <openssl/pem.h>
#include <openssl/pkcs12.h>
#include <openssl/provider.h>
#include <openssl/rand.h>
#include <openssl/rsa.h>
#include <openssl/ssl.h>
#include <openssl/x509v3.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "testkeys.h"

#define HOST "ssltest3.invalid"
#define BULK 65536

static int failures;
static unsigned char bulk[BULK], out[BULK + 64], back[BULK + 64];

static void check(const char *name, int ok)
{
    printf("%s %s\n", name, ok ? "ok" : "FAIL");
    if (!ok) {
        failures++;
        ERR_print_errors_fp(stdout);
    }
    ERR_clear_error();
    fflush(stdout);
}

/* prints the SHA-256 of a result: enough to compare two runs */
static void show(const char *name, const void *data, size_t n)
{
    unsigned char md[32];
    unsigned int len = 0, i;
    if (!EVP_Digest(data, n, md, &len, EVP_sha256(), NULL) || n == 0) {
        check(name, 0);
        return;
    }
    printf("%s ", name);
    for (i = 0; i < 16; i++)
        printf("%02x", md[i]);
    printf("\n");
    fflush(stdout);
}

static void digests(void)
{
    static const char *names[] = {"MD5", "SHA1", "SHA224", "SHA256", "SHA384", "SHA512", "SHA3-256", "SHA3-512",
                                  "RIPEMD160", "BLAKE2B512", "SM3"};
    unsigned char md[EVP_MAX_MD_SIZE];
    size_t i, off, step;
    unsigned int len;
    char label[64];
    for (i = 0; i < sizeof names / sizeof *names; i++) {
        EVP_MD *type = EVP_MD_fetch(NULL, names[i], NULL);
        EVP_MD_CTX *ctx = EVP_MD_CTX_new();
        int ok = type && EVP_DigestInit_ex(ctx, type, NULL);
        /* pieces of every size, aligned or not */
        for (off = 0, step = 1; ok && off < BULK; off += step, step = step * 3 % 4099 + 1)
            ok = EVP_DigestUpdate(ctx, bulk + off, off + step > BULK ? BULK - off : step);
        ok = ok && EVP_DigestFinal_ex(ctx, md, &len);
        snprintf(label, sizeof label, "digest-%s", names[i]);
        if (ok)
            show(label, md, len);
        else
            check(label, 0);
        EVP_MD_CTX_free(ctx);
        EVP_MD_free(type);
    }
}

static void cipher(OSSL_LIB_CTX *lib, const char *name)
{
    unsigned char key[64], iv[16], tag[16];
    char label[64];
    int i, n = 0, m = 0, ok, aead, ccm;
    size_t size = BULK - 16;            /* whole blocks: no padding question */
    EVP_CIPHER *type = EVP_CIPHER_fetch(lib, name, NULL);
    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    snprintf(label, sizeof label, "cipher-%s", name);
    if (!type) {
        check(label, 0);
        EVP_CIPHER_CTX_free(ctx);
        return;
    }
    for (i = 0; i < 64; i++)
        key[i] = (unsigned char)(i * 7 + 1);
    for (i = 0; i < 16; i++)
        iv[i] = (unsigned char)(0xf0 - i);
    aead = (EVP_CIPHER_get_flags(type) & EVP_CIPH_FLAG_AEAD_CIPHER) != 0;
    ccm = EVP_CIPHER_get_mode(type) == EVP_CIPH_CCM_MODE;
    ok = EVP_EncryptInit_ex2(ctx, type, NULL, NULL, NULL);
    if (ccm) {
        ok = ok && EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_SET_TAG, 16, NULL);
        size = 4096;
    }
    ok = ok && EVP_EncryptInit_ex2(ctx, NULL, key, iv, NULL);
    EVP_CIPHER_CTX_set_padding(ctx, 0);
    ok = ok && EVP_EncryptUpdate(ctx, out, &n, bulk, (int)size) && EVP_EncryptFinal_ex(ctx, out + n, &m);
    if (ok && aead)
        ok = EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_GET_TAG, 16, tag);
    if (ok) {
        memcpy(out + size, tag, aead ? 16 : 0);
        show(label, out, size + (aead ? 16 : 0));
    }
    ok = ok && EVP_DecryptInit_ex2(ctx, type, NULL, NULL, NULL);
    if (ccm)
        ok = ok && EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_SET_TAG, 16, tag);
    ok = ok && EVP_DecryptInit_ex2(ctx, NULL, key, iv, NULL);
    EVP_CIPHER_CTX_set_padding(ctx, 0);
    ok = ok && EVP_DecryptUpdate(ctx, back, &n, out, (int)size);
    if (ok && aead && !ccm)
        ok = EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_SET_TAG, 16, tag);
    ok = ok && (ccm || EVP_DecryptFinal_ex(ctx, back + n, &m)) && !memcmp(back, bulk, size);
    snprintf(label, sizeof label, "decrypt-%s", name);
    check(label, ok);
    EVP_CIPHER_CTX_free(ctx);
    EVP_CIPHER_free(type);
}

static void ciphers(void)
{
    static const char *names[] = {"AES-128-ECB", "AES-128-CBC", "AES-256-CBC", "AES-128-CTR", "AES-256-CTR",
        "AES-128-CFB", "AES-128-OFB", "AES-128-GCM", "AES-256-GCM", "AES-128-CCM", "AES-128-OCB", "AES-256-XTS",
        "ChaCha20-Poly1305", "CAMELLIA-128-CBC", "CAMELLIA-256-CTR", "ARIA-128-CBC", "SM4-CBC", "DES-EDE3-CBC"};
    static const char *old[] = {"DES-CBC", "BF-CBC", "RC4", "CAST5-CBC", "IDEA-CBC", "SEED-CBC"};
    size_t i;
    OSSL_LIB_CTX *lib = OSSL_LIB_CTX_new();
    OSSL_PROVIDER *legacy;
    for (i = 0; i < sizeof names / sizeof *names; i++)
        cipher(NULL, names[i]);
    /* the legacy provider is inside libcrypto and only used when a program asks for it */
    legacy = OSSL_PROVIDER_load(lib, "legacy");
    check("legacy-provider-built-in", legacy != NULL);
    for (i = 0; legacy && i < sizeof old / sizeof *old; i++)
        cipher(lib, old[i]);
    OSSL_PROVIDER_unload(legacy);
    OSSL_LIB_CTX_free(lib);
}

static void derivations(void)
{
    unsigned char k[64];
    size_t n = 32;
    unsigned int len = 0;
    EVP_PKEY_CTX *ctx;
    check("hmac", HMAC(EVP_sha256(), "key", 3, bulk, BULK, k, &len) != NULL);
    show("hmac-sha256", k, len);
    check("pbkdf2", PKCS5_PBKDF2_HMAC("password", 8, bulk, 16, 1000, EVP_sha256(), sizeof k, k));
    show("pbkdf2-sha256", k, sizeof k);
    check("scrypt", EVP_PBE_scrypt("password", 8, bulk, 16, 1024, 8, 1, 0, k, sizeof k));
    show("scrypt", k, sizeof k);
    ctx = EVP_PKEY_CTX_new_id(EVP_PKEY_HKDF, NULL);
    check("hkdf", EVP_PKEY_derive_init(ctx) > 0 && EVP_PKEY_CTX_set_hkdf_md(ctx, EVP_sha384()) > 0
          && EVP_PKEY_CTX_set1_hkdf_key(ctx, bulk, 32) > 0 && EVP_PKEY_derive(ctx, k, &n) > 0);
    show("hkdf-sha384", k, n);
    EVP_PKEY_CTX_free(ctx);
}

static EVP_PKEY *read_key(const char *pem)
{
    BIO *b = BIO_new_mem_buf(pem, -1);
    EVP_PKEY *k = PEM_read_bio_PrivateKey(b, NULL, NULL, NULL);
    BIO_free(b);
    return k;
}

static X509 *read_cert(const char *pem)
{
    BIO *b = BIO_new_mem_buf(pem, -1);
    X509 *c = PEM_read_bio_X509(b, NULL, NULL, NULL);
    BIO_free(b);
    return c;
}

/* signs (deterministically), verifies, and checks that a changed message is refused */
static void sign(const char *name, EVP_PKEY *key, const char *md, const OSSL_PARAM *params)
{
    static unsigned char sig[8192];
    size_t n = sizeof sig;
    EVP_MD_CTX *ctx = EVP_MD_CTX_new();
    char label[64];
    int ok = key && EVP_DigestSignInit_ex(ctx, NULL, md, NULL, NULL, key, params)
        && EVP_DigestSign(ctx, sig, &n, bulk, 1000);
    snprintf(label, sizeof label, "sign-%s", name);
    if (ok)
        show(label, sig, n);
    else
        check(label, 0);
    snprintf(label, sizeof label, "verify-%s", name);
    EVP_MD_CTX_reset(ctx);
    ok = ok && EVP_DigestVerifyInit_ex(ctx, NULL, md, NULL, NULL, key, NULL)
        && EVP_DigestVerify(ctx, sig, n, bulk, 1000) == 1;
    EVP_MD_CTX_reset(ctx);
    ok = ok && EVP_DigestVerifyInit_ex(ctx, NULL, md, NULL, NULL, key, NULL)
        && EVP_DigestVerify(ctx, sig, n, bulk + 1, 1000) != 1;
    check(label, ok);
    EVP_MD_CTX_free(ctx);
    EVP_PKEY_free(key);
}

/* private keys that are just bytes */
static EVP_PKEY *raw_key(int type, size_t n, int seed)
{
    unsigned char k[64];
    size_t i;
    for (i = 0; i < n; i++)
        k[i] = (unsigned char)(seed + 3 * i);
    return EVP_PKEY_new_raw_private_key(type, NULL, k, n);
}

/* an EC key from a fixed private number; the public point is computed here */
static EVP_PKEY *ec_key(const char *group, int seed)
{
    unsigned char priv[48], pub[200];
    size_t i, publen;
    int nid = OBJ_sn2nid(group);
    EC_GROUP *g = EC_GROUP_new_by_curve_name(nid);
    EC_POINT *p = EC_POINT_new(g);
    BIGNUM *d;
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM *params;
    EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *key = NULL;
    for (i = 0; i < sizeof priv; i++)
        priv[i] = (unsigned char)(seed + 5 * i);
    priv[0] &= 0x7f;
    d = BN_bin2bn(priv, nid == NID_X9_62_prime256v1 ? 32 : 48, NULL);
    EC_POINT_mul(g, p, d, NULL, NULL, NULL);
    publen = EC_POINT_point2oct(g, p, POINT_CONVERSION_UNCOMPRESSED, pub, sizeof pub, NULL);
    OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group, 0);
    OSSL_PARAM_BLD_push_BN(bld, OSSL_PKEY_PARAM_PRIV_KEY, d);
    OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub, publen);
    params = OSSL_PARAM_BLD_to_param(bld);
    if (EVP_PKEY_fromdata_init(ctx) <= 0 || EVP_PKEY_fromdata(ctx, &key, EVP_PKEY_KEYPAIR, params) <= 0)
        key = NULL;
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    EVP_PKEY_CTX_free(ctx);
    BN_free(d);
    EC_POINT_free(p);
    EC_GROUP_free(g);
    return key;
}

/* a finite field DH key of a named group: private key fixed, public key = 2^x mod p */
static EVP_PKEY *dh_key(int seed)
{
    unsigned char priv[32];
    size_t i;
    BIGNUM *x, *p = BN_get_rfc3526_prime_2048(NULL), *y = BN_new(), *g = BN_new();
    BN_CTX *bn = BN_CTX_new();
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM *params;
    EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new_from_name(NULL, "DH", NULL);
    EVP_PKEY *key = NULL;
    for (i = 0; i < sizeof priv; i++)
        priv[i] = (unsigned char)(seed + 11 * i);
    x = BN_bin2bn(priv, sizeof priv, NULL);
    BN_set_word(g, 2);
    BN_mod_exp(y, g, x, p, bn);
    OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, "modp_2048", 0);
    OSSL_PARAM_BLD_push_BN(bld, OSSL_PKEY_PARAM_PRIV_KEY, x);
    OSSL_PARAM_BLD_push_BN(bld, OSSL_PKEY_PARAM_PUB_KEY, y);
    params = OSSL_PARAM_BLD_to_param(bld);
    if (EVP_PKEY_fromdata_init(ctx) <= 0 || EVP_PKEY_fromdata(ctx, &key, EVP_PKEY_KEYPAIR, params) <= 0)
        key = NULL;
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    EVP_PKEY_CTX_free(ctx);
    BN_CTX_free(bn);
    BN_free(x);
    BN_free(y);
    BN_free(g);
    BN_free(p);
    return key;
}

/* both sides must get the same secret */
static void exchange(const char *name, EVP_PKEY *a, EVP_PKEY *b)
{
    unsigned char s1[512], s2[512];
    size_t n1 = sizeof s1, n2 = sizeof s2;
    EVP_PKEY_CTX *c1 = a ? EVP_PKEY_CTX_new(a, NULL) : NULL, *c2 = b ? EVP_PKEY_CTX_new(b, NULL) : NULL;
    char label[64];
    int ok = c1 && c2 && EVP_PKEY_derive_init(c1) > 0 && EVP_PKEY_derive_set_peer(c1, b) > 0
        && EVP_PKEY_derive(c1, s1, &n1) > 0 && EVP_PKEY_derive_init(c2) > 0 && EVP_PKEY_derive_set_peer(c2, a) > 0
        && EVP_PKEY_derive(c2, s2, &n2) > 0 && n1 == n2 && !memcmp(s1, s2, n1);
    snprintf(label, sizeof label, "exchange-%s", name);
    if (ok)
        show(label, s1, n1);
    else
        check(label, 0);
    EVP_PKEY_CTX_free(c1);
    EVP_PKEY_CTX_free(c2);
    EVP_PKEY_free(a);
    EVP_PKEY_free(b);
}

static EVP_PKEY *seeded_key(const char *type, const char *param, size_t n)
{
    unsigned char seed[64];
    size_t i;
    OSSL_PARAM params[2];
    EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new_from_name(NULL, type, NULL);
    EVP_PKEY *key = NULL;
    for (i = 0; i < n; i++)
        seed[i] = (unsigned char)(9 + 13 * i);
    params[0] = OSSL_PARAM_construct_octet_string(param, seed, n);
    params[1] = OSSL_PARAM_construct_end();
    if (!ctx || EVP_PKEY_keygen_init(ctx) <= 0 || EVP_PKEY_CTX_set_params(ctx, params) <= 0
        || EVP_PKEY_generate(ctx, &key) <= 0)
        key = NULL;
    EVP_PKEY_CTX_free(ctx);
    return key;
}

static void mlkem(void)
{
    unsigned char wrapped[2048], s1[64], s2[64], ikme[32] = {42};
    size_t n = sizeof wrapped, n1 = sizeof s1, n2 = sizeof s2;
    OSSL_PARAM params[2];
    EVP_PKEY *key = seeded_key("ML-KEM-768", OSSL_PKEY_PARAM_ML_KEM_SEED, 64);
    EVP_PKEY_CTX *e = key ? EVP_PKEY_CTX_new_from_pkey(NULL, key, NULL) : NULL;
    EVP_PKEY_CTX *d = key ? EVP_PKEY_CTX_new_from_pkey(NULL, key, NULL) : NULL;
    int ok;
    params[0] = OSSL_PARAM_construct_octet_string(OSSL_KEM_PARAM_IKME, ikme, sizeof ikme);
    params[1] = OSSL_PARAM_construct_end();
    ok = e && d && EVP_PKEY_encapsulate_init(e, params) > 0 && EVP_PKEY_encapsulate(e, wrapped, &n, s1, &n1) > 0
        && EVP_PKEY_decapsulate_init(d, NULL) > 0 && EVP_PKEY_decapsulate(d, s2, &n2, wrapped, n) > 0
        && n1 == n2 && !memcmp(s1, s2, n1);
    check("kem-ML-KEM-768", ok);
    if (ok)
        show("kem-ML-KEM-768-ciphertext", wrapped, n);
    EVP_PKEY_CTX_free(e);
    EVP_PKEY_CTX_free(d);
    EVP_PKEY_free(key);
}

static void asymmetric(void)
{
    unsigned int one = 1;
    OSSL_PARAM det[2], pure[2];
    int deterministic = 1;
    unsigned char c[512], p[512];
    size_t n = sizeof c, m = sizeof p;
    EVP_PKEY *rsa = read_key(LEAF_KEY);
    EVP_PKEY_CTX *e = EVP_PKEY_CTX_new(rsa, NULL), *d = EVP_PKEY_CTX_new(rsa, NULL);
    det[0] = OSSL_PARAM_construct_uint(OSSL_SIGNATURE_PARAM_NONCE_TYPE, &one);
    det[1] = OSSL_PARAM_construct_end();
    pure[0] = OSSL_PARAM_construct_int(OSSL_SIGNATURE_PARAM_DETERMINISTIC, &deterministic);
    pure[1] = OSSL_PARAM_construct_end();

    check("rsa-oaep", e && d && EVP_PKEY_encrypt_init(e) > 0 && EVP_PKEY_CTX_set_rsa_padding(e, RSA_PKCS1_OAEP_PADDING) > 0
          && EVP_PKEY_encrypt(e, c, &n, bulk, 100) > 0 && EVP_PKEY_decrypt_init(d) > 0
          && EVP_PKEY_CTX_set_rsa_padding(d, RSA_PKCS1_OAEP_PADDING) > 0 && EVP_PKEY_decrypt(d, p, &m, c, n) > 0
          && m == 100 && !memcmp(p, bulk, 100));
    EVP_PKEY_CTX_free(e);
    EVP_PKEY_CTX_free(d);
    EVP_PKEY_free(rsa);

    sign("RSA-2048-SHA256", read_key(LEAF_KEY), "SHA256", NULL);
    sign("DSA-2048-SHA256", read_key(DSA_KEY), "SHA256", det);
    sign("ECDSA-P256", ec_key("prime256v1", 3), "SHA256", det);
    sign("ECDSA-P384", ec_key("secp384r1", 4), "SHA384", det);
    sign("Ed25519", raw_key(EVP_PKEY_ED25519, 32, 1), NULL, NULL);
    sign("Ed448", raw_key(EVP_PKEY_ED448, 57, 2), NULL, NULL);
    sign("ML-DSA-65", seeded_key("ML-DSA-65", OSSL_PKEY_PARAM_ML_DSA_SEED, 32), NULL, pure);
    exchange("X25519", raw_key(EVP_PKEY_X25519, 32, 5), raw_key(EVP_PKEY_X25519, 32, 6));
    exchange("X448", raw_key(EVP_PKEY_X448, 56, 7), raw_key(EVP_PKEY_X448, 56, 8));
    exchange("ECDH-P256", ec_key("prime256v1", 9), ec_key("prime256v1", 10));
    exchange("ECDH-P384", ec_key("secp384r1", 11), ec_key("secp384r1", 12));
    exchange("DH-2048", dh_key(13), dh_key(14));
    mlkem();
}

static void containers(void)
{
    EVP_PKEY *key = read_key(LEAF_KEY), *key2 = NULL;
    X509 *cert = read_cert(LEAF_PEM), *cert2 = NULL, *ca = read_cert(CA_PEM);
    PKCS12 *p12 = PKCS12_create("secret", "test", key, cert, NULL, 0, 0, 0, 0, 0);
    X509_STORE *store = X509_STORE_new();
    BIO *in = BIO_new_mem_buf(bulk, 1000), *mem = BIO_new(BIO_s_mem());
    CMS_ContentInfo *cms;
    char *data = NULL;
    check("pkcs12", p12 && PKCS12_parse(p12, "secret", &key2, &cert2, NULL) && !X509_cmp(cert, cert2));
    X509_STORE_add_cert(store, ca);
    X509_STORE_set_purpose(store, X509_PURPOSE_ANY);
    cms = CMS_sign(cert, key, NULL, in, CMS_BINARY);
    check("cms-sign-verify", cms && CMS_verify(cms, NULL, store, NULL, mem, CMS_BINARY) == 1
          && BIO_get_mem_data(mem, &data) == 1000 && !memcmp(data, bulk, 1000));
    CMS_ContentInfo_free(cms);
    BIO_free(in);
    BIO_free(mem);
    PKCS12_free(p12);
    X509_STORE_free(store);
    X509_free(cert);
    X509_free(cert2);
    X509_free(ca);
    EVP_PKEY_free(key);
    EVP_PKEY_free(key2);
}

struct tls {
    int version;                /* of client and server */
    const char *suite, *group;  /* TLS 1.3 suite or TLS 1.2 cipher list */
    const char *cert, *key, *host;
};

/* One handshake over memory, the client verifying the certificate and the name, then 16 KB each way.
 * Returns 1 when everything worked; "what" receives version and cipher, or the verification error. */
static int handshake(const struct tls *t, char *what, size_t size)
{
    SSL_CTX *sc = SSL_CTX_new(TLS_server_method()), *cc = SSL_CTX_new(TLS_client_method());
    SSL *s = NULL, *c = NULL;
    BIO *cbio, *sbio;
    X509 *ca = read_cert(CA_PEM), *cert = read_cert(t->cert);
    EVP_PKEY *key = read_key(t->key);
    unsigned char buf[16384];
    int i, ok = 0, done = 0;
    snprintf(what, size, "setup");
    if (!SSL_CTX_use_certificate(sc, cert) || !SSL_CTX_use_PrivateKey(sc, key))
        goto end;
    SSL_CTX_set_dh_auto(sc, 1);
    X509_STORE_add_cert(SSL_CTX_get_cert_store(cc), ca);
    SSL_CTX_set_verify(cc, SSL_VERIFY_PEER, NULL);
    if (t->version) {
        if (t->version < TLS1_2_VERSION) {
            SSL_CTX_set_security_level(sc, 0);
            SSL_CTX_set_security_level(cc, 0);
        }
        SSL_CTX_set_min_proto_version(sc, t->version);
        SSL_CTX_set_min_proto_version(cc, t->version);
        SSL_CTX_set_max_proto_version(sc, t->version);
        SSL_CTX_set_max_proto_version(cc, t->version);
    }
    if (t->suite && t->version == TLS1_3_VERSION && !SSL_CTX_set_ciphersuites(cc, t->suite))
        goto end;
    if (t->suite && t->version == TLS1_2_VERSION && !SSL_CTX_set_cipher_list(cc, t->suite))
        goto end;
    if (t->group && !SSL_CTX_set1_groups_list(cc, t->group))
        goto end;
    s = SSL_new(sc);
    c = SSL_new(cc);
    SSL_set_tlsext_host_name(c, t->host);
    SSL_set1_host(c, t->host);
    if (!BIO_new_bio_pair(&cbio, 0, &sbio, 0))
        goto end;
    SSL_set_bio(c, cbio, cbio);
    SSL_set_bio(s, sbio, sbio);
    SSL_set_connect_state(c);
    SSL_set_accept_state(s);
    for (i = 0; i < 100 && done != 3; i++) {
        if (SSL_do_handshake(c) == 1)
            done |= 1;
        if (SSL_do_handshake(s) == 1)
            done |= 2;
    }
    if (done != 3) {
        long r = SSL_get_verify_result(c);
        snprintf(what, size, "refused: %s", r == X509_V_OK ? "protocol" : X509_verify_cert_error_string(r));
        goto end;
    }
    snprintf(what, size, "%s %s", SSL_get_version(c), SSL_get_cipher_name(c));
    ok = SSL_write(c, bulk, sizeof buf) == sizeof buf && SSL_read(s, buf, sizeof buf) == sizeof buf
        && !memcmp(buf, bulk, sizeof buf) && SSL_write(s, bulk + 1, sizeof buf) == sizeof buf
        && SSL_read(c, buf, sizeof buf) == sizeof buf && !memcmp(buf, bulk + 1, sizeof buf);
end:
    SSL_free(c);
    SSL_free(s);
    SSL_CTX_free(sc);
    SSL_CTX_free(cc);
    X509_free(ca);
    X509_free(cert);
    EVP_PKEY_free(key);
    ERR_clear_error();
    return ok;
}

static void tls(void)
{
    static const struct { const char *name; struct tls t; int works; } cases[] = {
        {"default", {0, NULL, NULL, LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"13-aes128-x25519", {TLS1_3_VERSION, "TLS_AES_128_GCM_SHA256", "X25519", LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"13-aes256-p256", {TLS1_3_VERSION, "TLS_AES_256_GCM_SHA384", "P-256", LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"13-chacha-p384", {TLS1_3_VERSION, "TLS_CHACHA20_POLY1305_SHA256", "P-384", LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"13-mlkem", {TLS1_3_VERSION, NULL, "X25519MLKEM768", LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"12-ecdhe-aes128gcm", {TLS1_2_VERSION, "ECDHE-RSA-AES128-GCM-SHA256", NULL, LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"12-ecdhe-chacha", {TLS1_2_VERSION, "ECDHE-RSA-CHACHA20-POLY1305", NULL, LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"12-ecdhe-aes256cbc", {TLS1_2_VERSION, "ECDHE-RSA-AES256-SHA384", NULL, LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"12-dhe-aes256gcm", {TLS1_2_VERSION, "DHE-RSA-AES256-GCM-SHA384", NULL, LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"12-rsa-aes128sha", {TLS1_2_VERSION, "AES128-SHA", NULL, LEAF_PEM, LEAF_KEY, HOST}, 1},
        {"expired", {0, NULL, NULL, EXPIRED_PEM, EXPIRED_KEY, HOST}, 0},
        {"wrong-name", {0, NULL, NULL, LEAF_PEM, LEAF_KEY, "other.invalid"}, 0},
        {"tls11-not-built", {TLS1_1_VERSION, NULL, NULL, LEAF_PEM, LEAF_KEY, HOST}, 0},
        {"tls10-not-built", {TLS1_VERSION, NULL, NULL, LEAF_PEM, LEAF_KEY, HOST}, 0},
    };
    size_t i;
    char what[200];
    for (i = 0; i < sizeof cases / sizeof *cases; i++) {
        int ok = handshake(&cases[i].t, what, sizeof what);
        printf("tls-%s %s %s\n", cases[i].name, ok == cases[i].works ? "ok" : "FAIL", what);
        if (ok != cases[i].works)
            failures++;
        fflush(stdout);
    }
}

static void *worker(void *arg)
{
    struct tls t = {0, NULL, NULL, LEAF_PEM, LEAF_KEY, HOST};
    char what[200];
    int i;
    for (i = 0; i < 5; i++)
        if (!handshake(&t, what, sizeof what))
            return NULL;
    return arg;
}

/* 64-bit atomics of this build go through locks: several threads at once */
static void threads(void)
{
    pthread_t t[4];
    int i, ok = 1;
    void *result;
    for (i = 0; i < 4; i++)
        ok = !pthread_create(&t[i], NULL, worker, &failures) && ok;
    for (i = 0; i < 4; i++) {
        pthread_join(t[i], &result);
        ok = ok && result;
    }
    check("tls-threads", ok);
}

/* The certificates used when a program does not choose any: those of the ca-certificates package */
static void defaults(void)
{
    X509_STORE *store = X509_STORE_new();
    FILE *f = fopen(X509_get_default_cert_file(), "r");
    X509 *c;
    int count = 0;
    printf("# default certificate file: %s\n# %s\n", X509_get_default_cert_file(), OpenSSL_version(OPENSSL_DIR));
    if (f) {
        while ((c = PEM_read_X509(f, NULL, NULL, NULL))) {
            count++;
            X509_free(c);
        }
        fclose(f);
        ERR_clear_error();
    }
    printf("default-certificates %d\n", count);
    check("default-store", count > 50 && X509_STORE_set_default_paths(store));
    X509_STORE_free(store);
}

int main(void)
{
    unsigned char r1[32], r2[32];
    time_t start = time(NULL);
    int i;
    for (i = 0; i < BULK; i++)
        bulk[i] = (unsigned char)(i * 31 + (i >> 8));
    printf("version %s / %s\n", OpenSSL_version(OPENSSL_VERSION_STRING), OPENSSL_VERSION_STR);
    check("random", RAND_bytes(r1, 32) == 1 && RAND_bytes(r2, 32) == 1 && memcmp(r1, r2, 32));
    digests();
    derivations();
    ciphers();
    asymmetric();
    containers();
    tls();
    threads();
    defaults();
    printf("ssltest3: %d failures\n", failures);
    printf("# %ld seconds\n", (long)(time(NULL) - start));
    return failures != 0;
}
