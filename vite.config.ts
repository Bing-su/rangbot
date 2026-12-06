// Resolve the project alias correctly on Windows and Unix.
import { fileURLToPath } from "node:url";

import { svelte } from "@sveltejs/vite-plugin-svelte";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite-plus";

import { buildRevisionPlugin } from "./scripts/build-revision";
import { precompiledContentPlugin } from "./src/compiler/vite-content";

const toolingIgnorePatterns = [
  ".agent/**",
  ".agents/**",
  ".claude/**",
  ".codex/**",
  ".continue/**",
  ".cursor/**",
  ".gemini/**",
  ".opencode/**",
  ".pi/**",
  ".roo/**",
  ".windsurf/**",
  "agent/**",
  "tools/oxlint/anti-slop/**",
];

export default defineConfig({
  fmt: { sortImports: true, svelte: true, ignorePatterns: ["**/*.toml", ...toolingIgnorePatterns] },
  lint: {
    categories: {
      correctness: "error",
      perf: "error",
      restriction: "error",
      suspicious: "error",
    },
    env: { browser: true },
    ignorePatterns: ["src/lib/shadcn/**", "**/*.toml", ...toolingIgnorePatterns],
    jsPlugins: [{ name: "anti-slop", specifier: "./tools/oxlint/anti-slop/index.ts" }],
    options: {
      denyWarnings: true,
      reportUnusedDisableDirectives: "error",
      typeAware: true,
      typeCheck: true,
    },
    plugins: ["typescript", "unicorn", "oxc", "import", "promise", "vitest"],
    overrides: [
      {
        // Vite bundles its config and the static compiler before the project's $src alias exists.
        files: [
          "src/compiler/compile-content.ts",
          "src/compiler/timeline-translations.ts",
          "src/compiler/vite-content.ts",
          "src/engine/content.ts",
          "src/engine/log/events/combatants.ts",
          "src/engine/log/events/director.ts",
          "src/engine/log/events/gauges.ts",
          "src/engine/log/events/periodic-effects.ts",
          "src/engine/log/events/status-snapshots.ts",
          "src/engine/log/protocol-log.ts",
          "src/engine/timeline/timeline-document.ts",
          "src/engine/timeline/timeline-signal.ts",
        ],
        rules: { "import/no-relative-parent-imports": "off" },
      },
      {
        files: ["src/build-revision.d.ts"],
        // Ambient virtual-module declarations must remain scripts, not module augmentations.
        rules: { "import/unambiguous": "off" },
      },
      {
        files: ["vite.config.ts", "svelte.config.js", "playwright.config.ts"],
        // These tools load their configuration from the module's default export.
        rules: { "import/no-default-export": "off" },
      },
    ],
    rules: {
      "anti-slop/no-chained-type-assertions": "error",
      "anti-slop/no-conditional-empty-object-spread": "error",
      "anti-slop/no-known-value-widening": "error",
      "anti-slop/no-module-mocking": "error",
      "anti-slop/no-object-parameters": "error",
      "anti-slop/no-reflect-apply": "error",
      "anti-slop/no-reflect-get": "error",
      "anti-slop/no-runtime-typeof": "error",
      "anti-slop/no-shape-in-symbol-names": "error",
      "anti-slop/no-unknown-parameters": "error",
      "anti-slop/no-unknown-returns": "error",
      "anti-slop/no-unknown-type-aliases": "error",
      "anti-slop/no-unsafe-dictionary-type": "error",
      "anti-slop/no-widen-then-assert": "error",
      "anti-slop/require-safety-comment-for-type-assertion": "error",
      curly: ["error", "all"],
      "import/no-cycle": "error",
      "import/no-duplicates": "error",
      "import/no-mutable-exports": "error",
      "import/no-self-import": "error",
      // Bound nesting and keep side effects separate so control flow is easy to follow.
      "max-depth": ["error", 4],
      "max-statements": ["error", 20],
      "max-nested-callbacks": ["error", 4],
      // Keep protocol/timing literals readable and allow separate type-only imports.
      "no-duplicate-imports": "off",
      "no-magic-numbers": "off",
      "no-multi-assign": "error",
      "no-nested-ternary": "error",
      "no-sequences": ["error", { allowInParentheses: false }],
      // Promise-returning functions must be async under typescript/promise-function-async.
      "oxc/no-async-await": "off",
      // The ES2022 target supports concise nullable reads and immutable object copies.
      "oxc/no-optional-chaining": "off",
      "oxc/no-rest-spread-properties": "off",
      "no-undefined": "off",
      "sort-imports": ["error", { ignoreDeclarationSort: true }],
      "typescript/no-explicit-any": "error",
      // Keep return annotations at module boundaries and infer straightforward local helpers.
      "typescript/explicit-function-return-type": "off",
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
      "vitest/max-expects": ["error", { max: 8 }],
    },
  },
  plugins: [
    precompiledContentPlugin(),
    buildRevisionPlugin(fileURLToPath(new URL(".", import.meta.url))),
    tailwindcss(),
    svelte(),
  ],
  // Lazy tabs load icon subpaths individually, which can invalidate Vite's optimized dependencies.
  optimizeDeps: { exclude: ["@lucide/svelte"] },
  build: {
    rolldownOptions: {
      output: {
        // Keep shared libraries in eager chunks; encounter preparation must finish before live input starts.
        codeSplitting: {
          groups: [
            {
              name: "ui",
              test: /node_modules[\\/](?:bits-ui|svelte|svelte-toolbelt|@floating-ui)[\\/]/,
            },
            { name: "validation", test: /node_modules[\\/]zod[\\/]/ },
          ],
        },
      },
    },
  },
  resolve: {
    alias: {
      $lib: fileURLToPath(new URL("src/lib", import.meta.url)),
      $project: fileURLToPath(new URL(".", import.meta.url)),
      $src: fileURLToPath(new URL("src", import.meta.url)),
    },
  },
  test: {
    pool: "threads",
    projects: [
      {
        extends: true,
        test: {
          name: "encounters",
          include: ["src/content/encounters/**/*.test.ts"],
          // Encounter tests share compiled content and create fresh sessions. Keep mocks and globals in isolated tests.
          isolate: false,
        },
      },
      {
        extends: true,
        test: {
          name: "isolated",
          include: ["src/**/*.test.ts", "tests/unit/**/*.test.ts"],
          exclude: ["src/content/encounters/**"],
        },
      },
    ],
    coverage: {
      provider: "v8",
      include: ["src/**/*.ts"],
      exclude: ["src/**/*.test.ts", "src/lib/shadcn/**"],
      reporter: ["text", "json", "html"],
    },
  },
});
