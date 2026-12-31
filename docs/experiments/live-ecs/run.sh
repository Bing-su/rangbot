set -eu
dest=src/engine/world
(cd ../control && bun ../trial/replay.mjs)
for mode in live reconstruct join;do
  cp ../trial/{store,map,mini,bit}.mjs "$dest/"
  if [ "$mode" != live ];then
    (cd "$dest" && patch --fuzz=0 -s -p1) <"../trial/$mode.patch"
  fi
  for variant in map mini bit;do
    echo "$mode $variant"
    cp "$dest/$variant.mjs" "$dest/backend.mjs"
    if [ "$mode" = join ]; then
      bun ../trial/join.mjs
    else
      bun ../trial/branches.mjs
      bun ../trial/replay.mjs
      if [ "$mode" = live ]; then
        node_modules/.bin/vp test run --maxWorkers=4
      else
        node_modules/.bin/vp test run --maxWorkers=4 Actor OrderedInputAdapter RaidR12s
      fi
    fi
  done
done
