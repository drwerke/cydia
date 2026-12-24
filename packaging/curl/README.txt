curl for iOS 6 (32-bit), with OpenSSL built into libcurl
=======================================================

Compiled for this repository, not by the curl authors. Provided as-is, without warranty of any kind.
Use at your own risk.

Quick help:
    curl https://example.org/                print a page
    curl -L -O https://example.org/file      download a file, following redirects
    curl -C - -O https://example.org/file    resume an interrupted download
    curl -V                                  versions, protocols and features
    curl --help all                          every option

Certificates: /usr/share/curl/cacert.pem (Mozilla list), used by default by curl and by every program that
loads libcurl. To use another file: --cacert FILE, or the CURL_CA_BUNDLE variable for the curl command.
The certificates installed in the iOS system are not used.

Different from the older curl 7.33.0 package: TLS 1.2 is the minimum; no DICT, GOPHER, RTSP, TELNET, TFTP
and no NTLM; no built-in manual.
