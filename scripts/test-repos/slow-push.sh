#!/usr/bin/env bash
# Builds a jj repository whose push to `origin` waits before it lands, so a push in Zanshin runs long enough to try
# switching projects, quitting and the confirmation windows by hand.
#
# Usage: scripts/test-repos/slow-push.sh [folder] [seconds]
#   folder   where to build it (default: ~/zanshin-test/slow-push); run again to start over
#   seconds  how long each push waits (default: 60)
#
# The folder holds `origin.git` (a bare Git repository whose pre-receive hook sleeps) and `work` (the jj repository to
# open in Zanshin). `main` is on origin already; one change on top of it waits to be pushed.
set -euo pipefail

dir="${1:-$HOME/zanshin-test/slow-push}"
delay="${2:-60}"
marker=".zanshin-test-repo"

if [[ ! "$delay" =~ ^[0-9]+$ ]]; then
  echo "seconds must be a whole number, got '$delay'" >&2
  exit 1
fi

# Starting over deletes only a folder this script made: anything else could be someone's work.
if [[ -e "$dir" ]]; then
  if [[ -e "$dir/$marker" ]]; then
    rm -rf "$dir"
  elif [[ -n "$(ls -A "$dir")" ]]; then
    echo "$dir exists and was not made by this script; choose another folder" >&2
    exit 1
  fi
fi
mkdir -p "$dir"
# The caller may have stood in the folder just deleted, and jj needs a working directory that exists.
cd "$dir"
touch "$marker"

git init --quiet --bare "$dir/origin.git"
jj git init --quiet "$dir/work"
cd "$dir/work"
jj git remote add origin "$dir/origin.git"

echo "A repository for trying a slow push in Zanshin." > README.md
jj commit --quiet -m "a change already on origin"
jj bookmark create --quiet main -r @-
jj git push --quiet --remote origin --bookmark main

# From here on every push waits.
cat > "$dir/origin.git/hooks/pre-receive" <<EOF
#!/bin/sh
sleep $delay
EOF
chmod +x "$dir/origin.git/hooks/pre-receive"

echo "It waits $delay s before git takes it." >> README.md
jj commit --quiet -m "a change to push"
jj bookmark set --quiet main -r @-

cat <<EOF
Ready: open $dir/work in Zanshin and push main; each push waits $delay s.
To push again afterwards, make a new change and move main onto it, or run this script again.
EOF
