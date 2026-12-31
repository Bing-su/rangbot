import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

import tailwindcss from "@tailwindcss/vite";
import type { Plugin } from "vite-plus";
import { defineConfig } from "vite-plus";

import { buildRevisionPlugin } from "./scripts/BuildRevision.res.js";
import { dataPattern, precompiledContentPlugin } from "./src/compiler/ViteContent.res.js";

const root = fileURLToPath(new URL(".", import.meta.url));
const ignored = [
  "**/*.toml",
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
  "src/**/*.res.js",
  "scripts/**/*.res.js",
  "tests/rescript/**/*.res.js",
  "lib/bs/**",
  "lib/ocaml/**",
];

const recompile: Plugin = {
  name: "rangbot-rescript",
  apply: "serve",
  handleHotUpdate({ file }) {
    // Compile before the revision hook reloads the running session.
    if (file.endsWith(".res") || file.endsWith(".resi") || file.endsWith("rescript.json")) {
      execFileSync("bun", ["run", "rescript", "build"]);
    }
  },
};

export default defineConfig({
  fmt: { sortImports: true, ignorePatterns: ignored },
  lint: {
    categories: {
      correctness: "error",
      perf: "error",
      restriction: "error",
      suspicious: "error",
    },
    env: {
      browser: true,
    },
    ignorePatterns: ignored,
    options: {
      denyWarnings: true,
      typeAware: true,
      typeCheck: true,
      reportUnusedDisableDirectives: "error",
    },
    plugins: ["unicorn", "oxc", "import", "promise", "vitest"],
    // Both tools discover their configuration through a default export.
    overrides: [
      {
        files: ["vite.config.ts", "playwright.config.ts"],
        rules: {
          "import/no-default-export": "off",
        },
      },
    ],
    rules: {
      curly: ["error", "all"],
      "import/no-cycle": "error",
      "import/no-duplicates": "error",
      "import/no-mutable-exports": "error",
      "import/no-self-import": "error",
      "max-depth": ["error", 4],
      "max-statements": ["error", 20],
      "max-nested-callbacks": ["error", 4],
      "no-duplicate-imports": "off",
      "no-magic-numbers": "off",
      "no-multi-assign": "error",
      "no-nested-ternary": "error",
      "no-sequences": [
        "error",
        {
          allowInParentheses: false,
        },
      ],
      "oxc/no-async-await": "off",
      "oxc/no-optional-chaining": "off",
      "oxc/no-rest-spread-properties": "off",
      "no-undefined": "off",
      "sort-imports": [
        "error",
        {
          ignoreDeclarationSort: true,
        },
      ],
      "vitest/max-expects": [
        "error",
        {
          max: 8,
        },
      ],
    },
  },
  plugins: [recompile, precompiledContentPlugin(), buildRevisionPlugin(root), tailwindcss()],
  // ReScript mirrors its sources in lib/bs during compilation.
  server: {
    watch: { ignored: ["**/.cache/**", "**/lib/bs/**", "**/lib/ocaml/**", "**/lib/build.lock"] },
  },
  // Optimize controls used by lazy tabs before they open and cause a dev-server reload.
  optimizeDeps: {
    include: [
      "@base-ui/react/accordion",
      "@base-ui/react/alert-dialog",
      "@base-ui/react/checkbox",
      "@base-ui/react/popover",
      "@base-ui/react/button",
      "@base-ui/react/select",
      "@base-ui/react/slider",
      "@base-ui/react/switch",
      "@base-ui/react/tabs",
    ],
  },
  build: {
    rolldownOptions: {
      onLog(level, log, forward) {
        // Base UI's server-component directive has no effect in the client WebView bundle.
        if (
          log.code === "MODULE_LEVEL_DIRECTIVE" &&
          log.message.includes('"use client"') &&
          log.message.replaceAll("\\", "/").includes("node_modules/@base-ui/")
        ) {
          return;
        }
        forward(level, log);
      },
      // Shared libraries stay eager so encounter preparation can finish before live input starts.
      output: {
        codeSplitting: {
          groups: [
            {
              name: "encounter-assets",
              test: dataPattern,
            },
            {
              name: "ui",
              test: /node_modules[\\/]@floating-ui[\\/]/,
            },
            {
              name: "validation",
              test: /node_modules[\\/]zod[\\/]/,
            },
          ],
        },
      },
    },
  },
  resolve: {
    alias: [{ find: "$project", replacement: root }],
  },
  test: {
    pool: "threads",
    projects: [
      {
        extends: true,
        test: {
          name: "encounters",
          include: ["tests/rescript/encounters/**/*_test.res.js"],
          // Encounter suites share compiled content and create independent sessions.
          isolate: false,
        },
      },
      {
        extends: true,
        test: {
          name: "isolated",
          include: [
            "tests/rescript/unit/**/*_test.res.js",
            "tests/rescript/content/**/*_test.res.js",
          ],
        },
      },
    ],
    coverage: {
      provider: "v8",
      include: ["src/**/*.res.js"],
      reporter: ["text", "json", "html"],
    },
  },
});
