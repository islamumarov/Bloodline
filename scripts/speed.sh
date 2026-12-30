#!/bin/sh
# scripts/speed.sh REPO [LOOK] measures build/Bloodline.app on a repository, in about 40 seconds. Windows
# open and scroll by themselves meanwhile. Leave them in front, and the computer alone.
# It works on a copy that shares nothing with REPO, and with settings of its own.
set -e
[ -d "$1" ] || { echo "usage: scripts/speed.sh REPO [Classic|Vein]" >&2; exit 1; }
look=${2:-Classic}
case $look in Classic | Vein) ;; *) echo "no look is called $look, only Classic and Vein" >&2; exit 1 ;; esac
repo=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
bin=$PWD/build/Bloodline.app/Contents/MacOS/Bloodline
[ -x "$bin" ] || { echo "run scripts/bundle.sh first" >&2; exit 1; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bloodline-speed.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/Library/Application Support/Bloodline" "$tmp/nothing"
echo "{ \"look\": \"$look\" }" > "$tmp/home/Library/Application Support/Bloodline/settings.json"
git clone -q --no-hardlinks "$repo" "$tmp/repo"
now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
run() { HOME="$tmp/home" BLOODLINE_TRACE=1 "$bin" "$@" 2>&1; }

echo "empty window:"
(cd "$tmp/nothing" && run --scroll-test 6) | grep commits=

echo "history:"
run "$tmp/repo" --scroll-test 6 | grep commits=

echo "search:"
run "$tmp/repo" --search-test 6 | grep commits=

# A thousand lines, a tenth of them changed.
i=0
while [ $i -lt 1000 ]; do echo "let value_$i = compute($i, \"text\")"; i=$((i + 1)); done > "$tmp/repo/0-speed.rs"
git -C "$tmp/repo" -c user.name=Speed -c user.email=speed@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null add 0-speed.rs
git -C "$tmp/repo" -c user.name=Speed -c user.email=speed@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm "speed"
sed -i '' 's/\(value_[0-9]*5 = \)compute/\1calculate/' "$tmp/repo/0-speed.rs"
echo "diff of 1,000 lines:"
run "$tmp/repo" --diff-test 6 | grep commits=

echo "status after saving a file:"
run "$tmp/repo" --scroll-test 8 > "$tmp/log" &
app=$!
n=0
# Wait for the first status.
while ! grep -q files= "$tmp/log" && [ $n -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
for i in 1 2 3 4 5; do
    sleep 0.8
    before=$(now_ms)
    echo x > "$tmp/repo/new-$i"
    sleep 0.6
    shown=$(tail -1 "$tmp/log" | sed -n 's/.*shown_at_ms=//p')
    [ -n "$shown" ] && [ "$shown" -ge "$before" ] && echo "status_ms=$((shown - before))" || echo "status_ms=more than 600"
done
wait $app
