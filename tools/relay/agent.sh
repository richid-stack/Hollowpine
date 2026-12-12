#!/usr/bin/env bash
# The relay loop, run on a free GitHub machine. Everything here is plain text that can be read in the repository.
#   bash tools/relay/agent.sh <minutes>
# It watches the branch "relay-cmd" for numbered command files (0001.sh = a shell script, 0002.py = Python run inside
# the live Blender window), runs each new one once, takes a screenshot of the virtual screen, and publishes the
# screenshot and the printed output to the branch "relay-out" (one commit, no history).
# Only people who can push to this repository can add commands. No secrets are available to commands.
set -u
MINUTES="${1:-25}"
END=$(( $(date +%s) + MINUTES * 60 ))
REPO_URL="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
export DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 MESA_GL_VERSION_OVERRIDE=4.5 MESA_GLSL_VERSION_OVERRIDE=450
export BLENDER="$PWD/blender/blender" GODOT="${GODOT:-}"
WORK="$RUNNER_TEMP/relay"; mkdir -p "$WORK/out" "$WORK/cmd" "$WORK/done" /tmp/relay_in /tmp/relay_out
echo "$GITHUB_RUN_ID" > "$WORK/out/RUN_ID.txt"

Xvfb :99 -screen 0 1600x900x24 >/dev/null 2>&1 &
sleep 3
"$BLENDER" --window-geometry 0 0 1600 900 --python tools/relay/blender_agent.py > "$WORK/blender.log" 2>&1 &
sleep 45
xdotool mousemove 798 657 click 1 2>/dev/null   # closes the first-start splash screen
sleep 2

publish() {
  import -window root "$WORK/out/$1.png" 2>/dev/null
  ( cd "$WORK/out" && rm -rf .git && git init -q -b relay-out && git add -A \
    && git -c user.name="relay" -c user.email="relay@users.noreply.github.com" commit -qm "relay $1" \
    && git push -qf "$REPO_URL" relay-out ) >/dev/null 2>&1
}
publish "ready"
echo "relay ready"

while [ "$(date +%s)" -lt "$END" ]; do
  rm -rf "$WORK/cmd"; mkdir -p "$WORK/cmd"
  if git fetch -q --depth 1 origin relay-cmd 2>/dev/null; then git archive FETCH_HEAD | tar -x -C "$WORK/cmd"; fi
  [ -e "$WORK/cmd/STOP" ] && { echo "stop requested"; break; }
  for f in $(ls "$WORK"/cmd/*.sh "$WORK"/cmd/*.py 2>/dev/null | sort); do
    id="$(basename "$f")"
    [ -e "$WORK/done/$id" ] && continue
    touch "$WORK/done/$id"
    case "$id" in
      *.sh) ( cd "$PWD" && timeout 240 bash "$f" ) > "$WORK/out/$id.txt" 2>&1 ;;
      *.py) rm -f "/tmp/relay_out/$id.txt"; cp "$f" "/tmp/relay_in/$id"
            for _ in $(seq 1 240); do [ -e "/tmp/relay_out/$id.txt" ] && break; sleep 0.5; done
            cp "/tmp/relay_out/$id.txt" "$WORK/out/$id.txt" 2>/dev/null || echo "no answer from Blender" > "$WORK/out/$id.txt" ;;
    esac
    sleep 1
    publish "${id%.*}"
  done
  sleep 3
done
echo "relay finished"
