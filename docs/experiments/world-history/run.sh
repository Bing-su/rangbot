# Invoke from the project root. Only disposable archives receive the trial code.
set -eu
root=$(git rev-parse --show-toplevel)
mkdir -p "$root/.cache"
work=$(mktemp -d "$root/.cache/world-history-XXXXXXXX")
trial="$root/docs/experiments/world-history"
live="$root/docs/experiments/live-ecs"
echo "Logs and sources in $work"
cd "$work"
echo '{"private":true,"type":"module"}' >package.json
npm install --ignore-scripts --no-audit --no-fund immutable@5.2.1
for variant in control current window persistent; do
  mkdir "$variant"
  git -C "$root" archive 8850aac6 | tar -x -C "$variant"
  cd "$variant"
  ln -s "$root/node_modules" node_modules
  if [ "$variant" != control ]; then
    patch -s --fuzz=0 -p1 <"$live/live.patch"
    cp "$live/map.mjs" src/engine/world/backend.mjs
    cp "$trial/$variant.mjs" src/engine/world/store.mjs
  fi
  if [ "$variant" = window ]; then
    patch -s --fuzz=0 -p1 <"$trial/window.patch"
  fi
  node_modules/.bin/rescript build
  if [ "$variant" != control ]; then
    log="$work/$variant.log"
    status=0
    node_modules/.bin/vp test run --maxWorkers=3 >"$log" 2>&1 || status=$?
    tail -7 "$log"
    case "$variant" in
      current) test "$status" -ne 0 && grep -q '36 failed | 7749 passed' "$log" || exit 1 ;;
      window) test "$status" -ne 0 && grep -q '52 failed | 7733 passed' "$log" || exit 1 ;;
      persistent) test "$status" -eq 0 && bun "$live/branches.mjs" || exit 1 ;;
    esac
  fi
  if [ "$variant" = persistent ] || [ "$variant" = control ]; then
    bun "$live/replay.mjs"
  fi
  cd "$work"
done
