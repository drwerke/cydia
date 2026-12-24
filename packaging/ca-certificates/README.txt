Root certificates for command line programs on iOS 6
====================================================

/etc/ssl/certs/cacert.pem      Mozilla CA list, as converted by the curl project
/usr/lib/ssl/cert.pem          link to it (path used by other distributions)
/usr/lib/ssl3/cert.pem         link to it (default of libssl3)

The certificates of iOS (Safari, apps) are not changed. A newer version of this package replaces the list:
changes made by hand to cacert.pem are lost.

Provided as-is, without warranty of any kind. Use at your own risk.
