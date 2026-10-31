# Research: newer encounter authoring formats

This is a historical source-based comparison, not a claim of runtime compatibility. Research date: 2026-10-31. After the comparison, KDL was selected for an initial implementation of timeline rows; see [content authoring](content-authoring.md) for the supported subset. The examples below propose possible syntax, not implemented branch or sync behavior.

See the [KDL, TOML and YAML authoring experiment](format-comparison/README.md) for the same encounter excerpt written in all three formats and checked with parsers.

## Candidates

| Candidate                                                                | Useful characteristics                                                                                                                                                                 | Cost or uncertainty for cactbot3                                                                                                                                                                                                                                                                                                                 |
| ------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [KDL 2](https://kdl.dev/spec/)                                           | Its 2024 specification describes ordered nodes with arguments, named properties and child nodes. Comments and nesting suit lists of events and sections.                               | The application must define and validate all encounter semantics. KDL specifies that the last duplicate property wins; reject duplicates before converting the syntax tree if that behavior is undesirable. The spec's `/-` discards a node: use an explicit field for disabled entries whose evidence must remain available.                    |
| [Ziggy](https://ziggy-lang.io/docs/getting-started/)                     | A newer JSON superset with comments, a separate schema language, editor tooling, and [tagged unions](https://ziggy-lang.io/docs/unions/) that could distinguish different event types. | Early-stage tooling; a suitable TypeScript/browser parser has not been established. Test whether conversion retains the information needed to identify tagged variants.                                                                                                                                                                          |
| [Pkl](https://pkl-lang.org/main/current/pkl-cli/index.html)              | An executable configuration language with types and validation. The repository already uses `hk.pkl`, so contributors may recognize it.                                                | Evaluation and imports are more than parsing data. An authoring/CI step can produce JSON, but live editing would need an evaluator and its resource policy. Its CLI defaults are not isolation for untrusted files: see the [threat model](https://pkl-lang.org/threat-model.html). Windows CLI availability does not establish browser support. |
| [Nickel](https://nickel-lang.org/user-manual/introduction/)              | A functional configuration language with types, composition and [contracts](https://nickel-lang.org/user-manual/contracts/); 1.0 was released in 2023.                                 | Its evaluation model and contract checking add toolchain complexity; lazy evaluation affects when errors surface. Windows distribution and browser integration need verification.                                                                                                                                                                |
| [KCL](https://www.kcl-lang.io/docs/0.12/user_docs/getting-started/intro) | Schema constraints and programmable configuration. Its [0.9 release](https://www.kcl-lang.io/blog/2024-07-05-kcl-0.9.0-release) describes Node.js and WebAssembly APIs.                | More powerful than a data format; API availability does not establish compatibility with this project's Bun, Vite+ and WebView2 versions or an acceptable bundle size.                                                                                                                                                                           |
| [CUE](https://cuelang.org/docs/)                                         | A configuration language combining values and constraints; its [export command](https://cuelang.org/docs/reference/command/cue-help-export/) can produce JSON.                         | Not a new format in the same sense as Ziggy; a useful comparison for validation and composition. An authoring tool or evaluator and its integration still need to be selected.                                                                                                                                                                   |

[The JavaScript KDL parser `@bgotink/kdl`](https://github.com/bgotink/kdl) documents KDL v2 support, browser use and preservation of formatting and comments. These are upstream claims, not a test of cactbot3's Bun, Vite+, TypeScript 6 or Windows WebView2 configuration. Source-location errors, duplicate handling, and editing/round-trip behavior must be evaluated in a prototype.

## Illustrative KDL

```kdl
timeline {
  event 12.5 id="raidwide" sync="ABCD"
  phase "choice" {
    branch "left" on="1234"
    branch "right" on="5678"
  }
}
```

These names and the meaning of the fields are hypothetical. In particular, nesting does not itself define when a branch is confirmed, how synchronization windows work, or how unknown branches appear. IDs in actual content would need appropriate event kinds and matching rules.

## Recommendation and decision boundary

1. Evaluate KDL 2 first for encounter data alongside a TOML or YAML baseline using the _same_ representative timeline. Compare a long sequence, simultaneous actions, asymmetric sync windows, unknown branches, repeats, comments, i18n keys, and a disabled sync with its reason preserved.
2. Prototype a parser-to-domain-model adapter and Zod validation. Check file/line diagnostics, duplicate keys, finite numeric ranges, and the quality of editor formatting. Replay both representations against the same anonymized fixtures; representation alone cannot establish encounter accuracy.
3. Consider Ziggy if its TypeScript tooling and conversion prove adequate. Consider Pkl, Nickel, KCL, or CUE when generated or composed content demonstrably saves enough work to justify an evaluator. An authoring-time evaluator that outputs validated data is a separate choice from adding a new runtime trigger language.
4. Preserve a versioned, format-independent encounter model and use TypeScript for the first version's dynamic trigger logic. Keep translation catalogs and other already agreed TOML uses separate from this undecided encounter-format evaluation.

Possible loading paths must be chosen explicitly: bundling validated generated data needs the authoring tool only during development or CI, while importing files at runtime needs a parser or evaluator on the user's Windows installation. Neither path implies third-party OverlayPlugin API compatibility. No candidate automatically supplies live ACT verification, event support, safe execution of untrusted code, or correct branch and sync semantics.
