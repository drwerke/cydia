# packages of apt.saurik.com (served over HTTP only: the SHA-256 is what is checked), sourced by the CLI scripts
saurik_deb() {      # name_version -> path in dl/
    local sum url="http://apt.saurik.com/debs/${1}_iphoneos-arm.deb" f="$DL/saurik/${1}_iphoneos-arm.deb"
    sum=$(awk -v n="$1" '$1 == n {print $2}' <<< "$SAURIK_DEBS")
    mkdir -p "$DL/saurik"
    [ -f "$f" ] || { curl -fsSL -o "$f.part$$" "$url" && mv "$f.part$$" "$f"; }
    echo "$sum  $f" | sha256sum -c --quiet - >&2 || return 1
    echo "$f"
}
saurik_dev() {      # headers and libraries of ncurses and readline for the iOS build -> $SDEV
    SDEV="$WORK/saurik-dev"
    [ "$TARGET" = ios ] || return 0
    local d
    for d in ncurses_5.7-15 readline_6.0-8; do d=$(saurik_deb $d); dpkg-deb -x "$d" "$SDEV"; done
}
