# Run inside an isolated trial directory with a fresh repo/ checkout.
set -eu
cd repo
dest=src/engine/world/ecs
mkdir -p "$dest"
cp ../trial/index.mjs "$dest"
patch -s -p1 <../trial/ecs.patch
node_modules/.bin/rescript build
for variant in map mini bit; do
  cp "../trial/$variant.mjs" "$dest/backend.mjs"
  node_modules/.bin/vp test run --maxWorkers=4
done
cp ../trial/map.mjs "$dest/backend.mjs"
for variant in player relations; do
  cp "../trial/$variant.mjs" "$dest/clone.mjs"
  sed '/^export function playerClone(/,/^}/c\export {playerClone} from "./clone.mjs";' ../trial/index.mjs > "$dest/index.mjs"
  node_modules/.bin/vp test run RaidR12s --maxWorkers=4
done
