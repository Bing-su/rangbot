type config
type plugin
type update = {file: string}
type log = {code?: string, message: string}
type url
type projectSpec = {
  name: string,
  @as("include") includes: array<string>,
  isolate?: bool,
}
type project = {@as("extends") extends_: bool, test: projectSpec}
type recompile = {name: string, apply: string, handleHotUpdate: update => unit}

@module("vite-plus") external defineConfig: 'settings => config = "defineConfig"
@module("@tailwindcss/vite") external tailwindcss: unit => plugin = "default"
@module("node:child_process")
external execFileSync: (string, array<string>) => unit = "execFileSync"
@module("node:url") external fileURLToPath: url => string = "fileURLToPath"
@new external url: (string, string) => url = "URL"
@val external moduleUrl: string = "import.meta.url"
external plugin: 'value => plugin = "%identity"

let fromRoot = relative => fileURLToPath(url("../" ++ relative, moduleUrl))
let toolingIgnorePatterns = [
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
]
let ignored = ["**/*.toml"]->Array.concat(toolingIgnorePatterns)

let lint = {
  "categories": {
    "correctness": "error",
    "perf": "error",
    "restriction": "error",
    "suspicious": "error",
  },
  "env": {"browser": true},
  "ignorePatterns": ignored,
  "options": {
    "denyWarnings": true,
    "reportUnusedDisableDirectives": "error",
  },
  "plugins": ["unicorn", "oxc", "import", "promise", "vitest"],
  "overrides": [
    {
      // Both tools discover hand-written entry points through a default export.
      "files": ["vite.config.mjs", "playwright.config.mjs"],
      "rules": dict{"import/no-default-export": "off"},
    },
  ],
  "rules": {
    "curly": ["error", "all"],
    "import/no-cycle": "error",
    "import/no-duplicates": "error",
    "import/no-mutable-exports": "error",
    "import/no-self-import": "error",
    // Bound nesting and keep side effects separate so control flow is easy to follow.
    "max-depth": ("error", 4),
    "max-statements": ("error", 20),
    "max-nested-callbacks": ("error", 4),
    // Keep protocol and timing literals readable.
    "no-duplicate-imports": "off",
    "no-magic-numbers": "off",
    "no-multi-assign": "error",
    "no-nested-ternary": "error",
    "no-sequences": ("error", {"allowInParentheses": false}),
    "oxc/no-async-await": "off",
    "oxc/no-optional-chaining": "off",
    "oxc/no-rest-spread-properties": "off",
    "no-undefined": "off",
    "sort-imports": ("error", {"ignoreDeclarationSort": true}),
    "vitest/max-expects": ("error", {"max": 8}),
  },
}

let recompile: recompile = {
  name: "rangbot-rescript",
  apply: "serve",
  handleHotUpdate: ({file}) => {
    // Compile before the revision hook reloads the running session.
    if (
      file->String.endsWith(".res") ||
      file->String.endsWith(".resi") ||
      file->String.endsWith("rescript.json")
    ) {
      execFileSync("bun", ["run", "rescript", "build"])
    }
  },
}
let onLog = (level, log: log, forward) => {
  let clientDirective =
    log.code == Some("MODULE_LEVEL_DIRECTIVE") &&
    log.message->String.includes("\"use client\"") &&
    log.message->String.replaceAll("\\", "/")->String.includes("node_modules/@base-ui/")

  // Base UI's server-component directive has no effect in the client WebView bundle.
  if !clientDirective {
    forward(level, log)
  }
}

let dependencies = [
  "@base-ui/react/accordion",
  "@base-ui/react/alert-dialog",
  "@base-ui/react/checkbox",
  "@base-ui/react/popover",
  "@base-ui/react/button",
  "@base-ui/react/select",
  "@base-ui/react/slider",
  "@base-ui/react/switch",
  "@base-ui/react/tabs",
]
let projects: array<project> = [
  {
    extends_: true,
    test: {
      name: "encounters",
      includes: ["tests/rescript/encounters/**/*_test.res.js"],
      // Encounter suites share compiled content and create independent sessions.
      isolate: false,
    },
  },
  {
    extends_: true,
    test: {
      name: "isolated",
      includes: ["tests/rescript/unit/**/*_test.res.js", "tests/rescript/content/**/*_test.res.js"],
    },
  },
]
let test = {
  "pool": "threads",
  "projects": projects,
  "coverage": {
    "provider": "v8",
    "include": ["src/**/*.res.js"],
    "reporter": ["text", "json", "html"],
  },
}

let config = defineConfig({
  "fmt": {"sortImports": true, "ignorePatterns": ignored},
  "lint": lint,
  "plugins": [
    plugin(recompile),
    plugin(ViteContent.precompiledContentPlugin()),
    plugin(BuildRevision.buildRevisionPlugin(fromRoot(""))),
    tailwindcss(),
  ],
  // ReScript mirrors its sources in lib/bs during compilation.
  "server": {"watch": {"ignored": ["**/lib/bs/**", "**/lib/ocaml/**", "**/lib/build.lock"]}},
  // Optimize controls used by lazy tabs before they open and cause a dev-server reload.
  "optimizeDeps": {"include": dependencies},
  "build": {
    "rolldownOptions": {
      "onLog": onLog,
      "output": {
        // Shared libraries stay eager so encounter preparation can finish before live input starts.
        "codeSplitting": {
          "groups": [
            {"name": "encounter-assets", "test": ViteContent.dataPattern},
            {"name": "ui", "test": /node_modules[\\/]@floating-ui[\\/]/},
            {"name": "validation", "test": /node_modules[\\/]zod[\\/]/},
          ],
        },
      },
    },
  },
  "resolve": {
    "alias": {"$project": fromRoot("")},
  },
  "test": test,
})
