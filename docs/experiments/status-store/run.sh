# Run in the patched archive, next to control/ and trial/.
set -eu
trial=$(realpath ../trial)
select_store() {
  if [ "$1" = mixed ]; then
    cp "$trial/pages.mjs" src/engine/world/backend.mjs
    patch -s --fuzz=0 -p1 <"$trial/mixed.patch"
  else
    cp "$trial/$1.mjs" src/engine/world/backend.mjs
  fi
}
for order in "control copy pages mixed immutable hamt" "hamt immutable mixed pages copy control" "mixed control immutable copy hamt pages"; do
  for backend in $order; do
    echo "$backend"
    if [ "$backend" = control ]; then
      (cd ../control && node --expose-gc "$trial/measure.mjs")
    else
      select_store "$backend"
      node --expose-gc "$trial/measure.mjs"
    fi
  done
done
for backend in copy pages mixed immutable hamt; do
  echo "$backend"
  select_store "$backend"
  node "$trial/size.mjs"
  node "$trial/probe.mjs"
  if [ "${1:-}" != --measure-only ]; then
    node_modules/.bin/vp test run --maxWorkers=3
  fi
done
