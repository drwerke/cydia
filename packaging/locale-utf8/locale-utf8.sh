# UTF-8 in login shells (package locale-utf8). Nothing is changed if a language is already set, for example by an
# SSH client. Change the value here to it_IT.UTF-8, de_DE.UTF-8, fr_FR.UTF-8 or es_ES.UTF-8 if you like.
if [ -z "$LANG" ] && [ -z "$LC_ALL" ] && [ -r /usr/share/locale/en_US.UTF-8/LC_CTYPE ]; then
    export LANG=en_US.UTF-8
fi
