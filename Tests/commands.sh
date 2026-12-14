#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export HOME="$(mktemp -d)"
trap 'rm -rf "$HOME"' EXIT
dir="$HOME/Library/Application Support/OffComms/sessions"
wait_for_session() {
    for _ in {1..120}; do
        for item in "$dir"/*; do if [[ -d "$item" ]]; then echo "$item"; return 0; fi; done
        sleep 0.01
    done
    return 1
}
./offcomms begin >/dev/null &
job=$!
wait_for_session >/dev/null
kill -TERM "$job"
wait "$job" && exit 1
[[ -z "$(./offcomms list)" ]]
./offcomms run /usr/bin/false &
job=$!
echo muted >"$(wait_for_session)/ack"
if wait "$job"; then exit 1; else [[ $? == 1 ]]; fi
[[ -z "$(./offcomms list)" ]]
./offcomms run /usr/bin/printf '%s' 'words ; $literal' >"$HOME/result" &
job=$!
path=$(wait_for_session)
[[ ! -s "$HOME/result" ]]
echo muted >"$path/ack"
wait "$job"
[[ "$(cat "$HOME/result")" == 'words ; $literal' && -z "$(./offcomms list)" ]]
echo 'PASS interrupted begin, command failure, quoted arguments, acknowledgement and cleanup'

./offcomms begin >"$HOME/id" &
job=$!
path=$(wait_for_session)
echo muted >"$path/ack"
wait "$job"
id=$(cat "$HOME/id")
[[ -d "$dir/$id" ]]
./offcomms end "$id"
./offcomms end "$id"
[[ -z "$(./offcomms list)" ]]
if ./offcomms end "../bad" 2>/dev/null; then exit 1; fi
echo 'PASS session retirement, duplicate end and malformed ID'
