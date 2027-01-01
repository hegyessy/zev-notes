# Runs before the release starts. Erlang can create its own control cookie,
# but another user on this machine could work out its value.
(
    cookie="$HOME/.erlang.cookie"
    [ ! -e "$cookie" ] || exit 0
    umask 077
    if new="$(mktemp "$cookie.XXXXXX")"; then
        trap 'rm -f "$new"' EXIT
        od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$new"
        # A link never replaces a cookie that another release just created.
        if [ "$(wc -c < "$new")" -eq 64 ] && chmod 400 "$new" &&
            { ln "$new" "$cookie" 2>/dev/null || [ -e "$cookie" ]; }; then
            exit 0
        fi
    fi
    echo "Cannot create $cookie. Give this user a home folder it can write to." >&2
    exit 1
)
# The launcher looked for a cookie before this file existed. Without it,
# "daemon" would wait forever for the app to answer.
COOKIE="${COOKIE:-$(cat "$HOME/.erlang.cookie")}"
