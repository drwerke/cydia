/* SPDX-License-Identifier: GPL-3.0-or-later
 * A program that uses libcurl the way git does: dynamic library, multi interface, CURLOPT_CAINFO. A second TLS
 * library is loaded first, as git and php do with OpenSSL 0.9.8, to show that the two do not get mixed.
 *   app URL [CA-file]     exit status: the CURLcode of the transfer */
#include <curl/curl.h>
#include <dlfcn.h>
#include <stdio.h>

static size_t drop(char *p, size_t size, size_t n, void *u) { (void)p; *(size_t *)u += size * n; return size * n; }

int main(int argc, char **argv)
{
    size_t got = 0;
    int running = 1, left;
    CURLcode result = CURLE_FAILED_INIT;
    CURLMsg *msg;
    if (argc < 2 || !dlopen("libssl.so.3", RTLD_NOW | RTLD_GLOBAL))
        return 125;
    curl_global_init(CURL_GLOBAL_ALL);
    CURL *easy = curl_easy_init();
    CURLM *multi = curl_multi_init();
    curl_easy_setopt(easy, CURLOPT_URL, argv[1]);
    curl_easy_setopt(easy, CURLOPT_WRITEFUNCTION, drop);
    curl_easy_setopt(easy, CURLOPT_WRITEDATA, &got);
    curl_easy_setopt(easy, CURLOPT_FAILONERROR, 1L);
    if (argc > 2)
        curl_easy_setopt(easy, CURLOPT_CAINFO, argv[2]);
    curl_multi_add_handle(multi, easy);
    while (running) {
        if (curl_multi_perform(multi, &running) != CURLM_OK)
            break;
        if (running)
            curl_multi_wait(multi, NULL, 0, 200, NULL);
    }
    while ((msg = curl_multi_info_read(multi, &left)))
        if (msg->msg == CURLMSG_DONE)
            result = msg->data.result;
    printf("%s: %zu bytes, %s\n", curl_version(), got, curl_easy_strerror(result));
    curl_multi_remove_handle(multi, easy);
    curl_easy_cleanup(easy);
    curl_multi_cleanup(multi);
    curl_global_cleanup();
    return (int)result;
}
