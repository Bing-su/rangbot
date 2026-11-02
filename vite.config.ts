// Resolve the project alias correctly on Windows and Unix.
// oxlint-disable-next-line import/no-nodejs-modules
import { fileURLToPath } from "node:url";

import { svelte } from "@sveltejs/vite-plugin-svelte";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite-plus";

export default defineConfig({
  fmt: { sortImports: true, svelte: true },
  lint: {
    categories: {
      correctness: "error",
      perf: "error",
      style: "error",
      suspicious: "error",
    },
    env: { browser: true },
    ignorePatterns: ["src/lib/shadcn/**", "**/*.toml"],
    options: {
      denyWarnings: true,
      reportUnusedDisableDirectives: "error",
      typeAware: true,
      typeCheck: true,
    },
    plugins: ["typescript", "unicorn", "oxc", "import", "promise"],
    rules: {
      curly: ["error", "all"],
      "import/no-cycle": "error",
      "import/no-duplicates": "error",
      "import/no-mutable-exports": "error",
      "import/no-self-import": "error",
      // Keep protocol/timing literals readable and allow separate type-only imports.
      "no-duplicate-imports": "off",
      "no-magic-numbers": "off",
      "no-nested-ternary": "error",
      "sort-imports": ["error", { ignoreDeclarationSort: true }],
      "typescript/no-explicit-any": "error",
      "typescript/no-floating-promises": "error",
      "typescript/no-misused-promises": "error",
      "typescript/no-non-null-assertion": "error",
      "typescript/no-unnecessary-condition": "error",
      "typescript/no-unnecessary-type-assertion": "error",
      "typescript/no-unsafe-argument": "error",
      "typescript/no-unsafe-assignment": "error",
      "typescript/no-unsafe-call": "error",
      "typescript/no-unsafe-member-access": "error",
      "typescript/no-unsafe-return": "error",
      "typescript/restrict-template-expressions": "error",
      "typescript/strict-boolean-expressions": "error",
      "typescript/switch-exhaustiveness-check": "error",
    },
  },
  plugins: [tailwindcss(), svelte()],
  resolve: { alias: { $lib: fileURLToPath(new URL("src/lib", import.meta.url)) } },
  test: { include: ["src/**/*.test.ts", "tests/unit/**/*.test.ts"] },
});
