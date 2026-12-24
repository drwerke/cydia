# SPDX-License-Identifier: GPL-3.0-or-later
# Headers the iOS SDK leaves out, from Apple's published xnu, plus our libproc.h (sourced by build scripts, after
# common.sh and versions-sys.sh).
fetch_xnu_headers() {       # destination folder
    mkdir -p "$1/sys" "$1/net"
    local path header sum f
    while read -r path header sum; do
        f="$XNU_TAG-$(basename "$header")"
        fetch "https://raw.githubusercontent.com/apple-oss-distributions/xnu/$XNU_TAG/$path" "$f"
        verify_sha256 "$sum" "$f"; cp "$DL/$f" "$1/$header"
    done <<LIST
bsd/sys/proc_info.h sys/proc_info.h $XNU_PROC_INFO_SHA256
bsd/sys/kern_control.h sys/kern_control.h $XNU_KERN_CONTROL_SHA256
bsd/net/route.h net/route.h $XNU_ROUTE_SHA256
bsd/net/if_types.h net/if_types.h $XNU_IF_TYPES_SHA256
LIST
    cp "$ROOT/patches/ios6-include/libproc.h" "$1/"
}
