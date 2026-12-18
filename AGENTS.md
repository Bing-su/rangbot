# Project instructions

## Release policy

- Before the first release, internal contracts may change without backward compatibility when needed to complete the requested task correctly. Update affected callers, content, fixtures, tests and documentation together; prefer a coherent replacement over compatibility layers for unreleased APIs. Preserve external protocol meanings and existing user data.

## Readability

- Write all code, including types, tests and content declarations, so a human can understand, author and modify it directly. Prefer descriptive names, explicit control flow and small functions with clear responsibilities over clever expressions, dense chains or elaborate generic types. Judge abstractions by whether they simplify actual callers. Line-count reduction is neither required nor sufficient.
- Keep lint rules as readability guardrails. Resolve violations by simplifying the code; use a narrowly scoped suppression with an intent comment only when it improves clarity. Passing lint alone does not establish readability.

## Maintenance responsibility

- The user owns the project's goals and product decisions. Act as a maintainer responsible for the complete implementation of the requested change.
- Within that scope, improve existing code directly and fix root causes. Do not preserve an internal structure merely because it already exists.
- Before adding or changing parsing, validation, defaults, state transitions, or mechanic logic, trace the affected entry points and look for an existing implementation of the same rule. Give rules that must change together one owner. Keep independently changing policies, such as encounter-specific cancellation and callouts, visible at their call sites.
- Choose the smallest coherent change, not necessarily the smallest diff. Preserve unrelated behavior and user work; report unrelated issues without expanding the task to fix them.
- Explain material behavior or contract changes and report what was verified.

## Design

- Prefer pure functions and immutable data for domain calculations. Isolate effects such as timers, I/O, rendering, and host communication at the edges.
- For content-authoring APIs and platform or lifecycle boundaries, allow objects, methods, and owned mutable state when they make callers easier to write and understand. Encapsulate validation, normalization, and lookup so authors work with domain concepts; for example, an actor-matching method can handle ID normalization internally.
- Keep mutation within the owning object's state, preserve explicit state-update and decision-return contracts, and treat engine snapshots as read-only.
- Use the existing Immer `produce` for nested state or collection updates when it is clearer than manual copying. Keep simple top-level replacements as object spreads. Mutate only the draft inside its synchronous callback; keep effects outside it and do not retain drafts or pass them to asynchronous work.
- Apply design by contract: make preconditions, postconditions, invariants, and failure modes explicit in types and interfaces. Validate untrusted inputs at boundaries; report invalid or unavailable data rather than inventing values. Before removing a check guaranteed by an internal contract, verify that the guarantee covers every affected execution path and add missing contract coverage at the shared boundary.
- Use the ReScript Zod bindings to validate external data, such as configuration, IPC messages, and imported content. Keep the schema and the decoded ReScript type together.
- Keep combat logic and content independent of the Windows host and display implementation. Live input and replay should exercise the same engine.

## UI

- Write web views in ReScript with React. Reuse the Base UI bindings and controls in `src/ui` for interactive elements. Use accessible native controls where they fit. Use semantic HTML for structure and Canvas for drawing.
- Design user-facing text for localization. Keep UI language, combat-content language, and game-log language independent.
- Use i18next and TOML for translation catalogs and content metadata. Author timeline rows in KDL as described in `docs/content-authoring.md`; write trigger logic in ReScript and register encounters with the authoring API. Keep formats required by tools or external protocols, such as `package.json` and IPC JSON, unchanged.

## Tools and checks

- Keep the root README concise, with a project overview and links. Reserve `docs/` for documentation intended for external users and contributors. By default, keep temporary work notes, investigation logs, and agent plans out of the repository. Keep required root files such as `AGENTS.md` and the license in place.
- Use `ast-grep` for structural code search and refactoring, `rg` for text search, and `sd` for literal or regex replacement. Use scripting for complex procedural transformations. Inspect broad rewrites before applying them when practical.
- Prefer structured documentation such as tables when it improves comparison. Comments should explain intent; include examples when useful.
- Tests may share input preparation and execution procedures; keep expected results independent of implementation output. Helpers should expose relevant timing and intermediate state so each test can express its own assertions.
- Exercise each affected entry point when changing a shared rule, including live input, replay, and preview where applicable. When a contract is implemented on both sides of a language or process boundary, test both implementations with the same boundary inputs and expected results.
- Follow the existing Vite+ and Bun scripts and C# analyzer settings. Run `bun run check` for web changes, `bun run build` for changes affecting the web build, and `bun run check:dotnet` for C# changes. Run relevant behavior tests for nontrivial logic and report checks that could not run.
- Keep build artifacts and installed dependencies out of version control; preserve existing user data and surface validation, persistence, and connection failures.
