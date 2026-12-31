# From the repository root with dependencies installed and CACTBOT_SOURCE set.
set -eu
root=$(git rev-parse --show-toplevel)
script=$root/docs/experiments/log-world
export LOG="$(realpath "${CACTBOT_SOURCE:?}/docs/logs/TheAbyssalFractureExtreme.log")"
printf '%s  %s\n' a5992e53bef80424ba29d0db4db00d0359c727e00532de0873ce49c67732f240 "$LOG" | sha256sum -c -
mkdir -p .cache
temp=$(mktemp -d "$root/.cache/log-world-XXXXXXXX")
echo "Aggregate results in $temp"
cp -R docs/experiments/status-store "$temp/trial"
cd "$temp"
echo '{"private":true,"type":"module"}' > package.json
npm install --ignore-scripts --no-audit --no-fund immutable@5.2.1 hamt_plus@1.0.2
for dir in control candidate; do
  mkdir "$dir"
  git -C "$root" archive 8850aac6 | tar -x -C "$dir"
  ln -s "$root/node_modules" "$dir/node_modules"
done
(cd control && node_modules/.bin/rescript build)
cd candidate
patch -s --fuzz=0 -p1 <"$root/docs/experiments/live-ecs/live.patch"
patch -s --fuzz=0 -p1 <../trial/status.patch
cp ../trial/store.mjs src/engine/world/
cp ../trial/copy.mjs src/engine/world/backend.mjs
node_modules/.bin/rescript build
for variant in control mixed hamt copy immutable pages; do
  cd "$temp/candidate"
  case "$variant" in
    control) cd ../control ;;
    mixed)
      cp ../trial/pages.mjs src/engine/world/backend.mjs
      patch -s --fuzz=0 -p1 <../trial/mixed.patch ;;
    *) cp "../trial/$variant.mjs" src/engine/world/backend.mjs ;;
  esac
  echo "$variant"
  node --expose-gc "$script/bench.mjs"
  case "$variant" in
    control|mixed|hamt)
      node --expose-gc "$script/bench.mjs" --rules
      args=()
      if [ "$variant" = control ]; then args=(--profile); fi
      node --expose-gc "$script/live.mjs" "${args[@]}" >"$temp/$variant.stats"
      cat "$temp/$variant.stats"
      cmp <(head -1 "$temp/control.stats") <(head -1 "$temp/$variant.stats")
      ;;
  esac
done
