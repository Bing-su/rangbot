import path from "node:path";

import { build } from "vite-plus";

await build({
  build: {
    outDir: path.join(process.env.OUT, "candidate-engine"),
    lib: {
      entry: "docs/experiments/log-world/entry.mjs",
      formats: ["es"],
      fileName: () => "engine.mjs",
    },
  },
});
