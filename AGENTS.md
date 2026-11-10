# Project instructions

## Release policy

- Before the first release, all project contract changes and breaking changes are allowed. Update affected callers, content, fixtures, tests and documentation together; prefer a coherent replacement over compatibility layers for unreleased APIs. Preserve external protocol meanings and existing user data.

## Readability

- Write all code, including types, tests and content declarations, so a human can understand, author and modify it directly. Prefer descriptive names, explicit control flow and small functions with clear responsibilities over clever expressions, dense chains or elaborate generic types. Use abstractions only when they make actual callers easier to read and write.
- Keep lint rules as readability guardrails. Resolve violations by simplifying the code; use a narrowly scoped suppression with an intent comment only when it improves clarity. Passing lint alone does not establish readability.

## Design

- Prefer pure functions and immutable data for domain calculations. Isolate effects such as timers, I/O, rendering, and host communication at the edges.
- For content-authoring APIs and platform or lifecycle boundaries, allow objects, methods, and owned mutable state when they make callers easier to write and understand. Encapsulate validation, normalization, and lookup so authors work with domain concepts; for example, an actor-matching method can handle ID normalization internally. Keep mutation within the owning object's state, preserve explicit state-update and decision-return contracts, and treat engine snapshots as read-only.
- Apply design by contract: make preconditions, postconditions, invariants, and failure modes explicit in types and interfaces. Validate untrusted inputs at boundaries; report invalid or unavailable data rather than inventing values. Avoid repeating validation for values already guaranteed by an internal contract.
- Use Zod for TypeScript runtime validation of external data, such as configuration, IPC messages, and imported content. Derive TypeScript types from schemas where appropriate.
- Keep combat logic and content independent of the Windows host and display implementation. Live input and replay should exercise the same engine.

## UI

- Use the project's shadcn-svelte components for interactive controls instead of raw HTML controls. Add a library component when needed; if none fits, use an accessible native control or a focused custom component. Use semantic HTML for structure and Canvas for drawing where appropriate.
- Keep shadcn-generated files under `src/lib/shadcn`; lint excludes this directory, while formatting and Svelte checks still apply. Keep project-authored code outside it.
- Design user-facing text for localization. Keep UI language, combat-content language, and game-log language independent.
- Use i18next and TOML for translation catalogs and content metadata. Author timeline rows in KDL as described in `docs/content-authoring.md`; use TypeScript for trigger logic. Keep formats required by tools or external protocols, such as `package.json` and IPC JSON, unchanged.

## Tools and checks

- Keep the root README concise, with a project overview and links. Place detailed documentation in `docs/`; keep required root files such as `AGENTS.md` and the license in place.
- Use `ast-grep` for structural code search and refactoring, `rg` for text search, and `sd` for literal or regex replacement. Use scripting for complex procedural transformations. Inspect broad rewrites before applying them when practical.
- Prefer structured documentation such as tables when it improves comparison. Comments should explain intent; include examples when useful.
- Follow the existing Vite+ and Bun scripts and C# analyzer settings. Run `bun run check` for web changes, `bun run build` for changes affecting the web build, and `bun run check:dotnet` for C# changes. Run relevant behavior tests for nontrivial logic and report checks that could not run.
- Keep build artifacts and installed dependencies out of version control; preserve existing user data and surface validation, persistence, and connection failures.
