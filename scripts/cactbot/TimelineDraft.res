module Source = TimelineParser

type draft = {complete: bool, files: dict<string>}
type event = {id: string, line: int, name: string, atMs: float, visible: bool}
type report = {
  diagnostics: array<Source.diagnostic>,
  events: array<event>,
  rows: array<CactbotInspect.timelineLine>,
}
@module("smol-toml") external stringify: report => string = "stringify"

// A draft keeps unsupported source visible for manual authoring.
let incomplete = (source, parsed: Source.parsed, diagnostics): draft => {
  let events = parsed.rows->Array.filterMap(row =>
    switch row {
    | Source.Event({id, line, name, atMs, visible}) => Some({id, line, name, atMs, visible})
    | _ => None
    }
  )
  {
    complete: false,
    files: dict{
      "conversion.toml": stringify({
        diagnostics,
        events,
        rows: CactbotInspect.inspectTimeline(source),
      }),
    },
  }
}

let timelineDraft = (source: StaticSource.source, triggerFields, options): draft => {
  let parsed = Source.parseTimeline(source)
  let lowered = TimelineLowering.lowerTimeline(parsed, options)
  switch lowered.timeline {
  | None => incomplete(source, parsed, lowered.diagnostics)
  | Some(timeline) =>
    try {
      let generated = TimelineRenderer.renderTimeline(timeline, options, triggerFields)
      {
        complete: true,
        files: dict{
          "timeline.kdl": generated.kdl,
          "en.toml": generated.english,
          "ko.toml": generated.korean,
          "conversion.toml": generated.sourceMap,
        },
      }
    } catch {
    | error =>
      incomplete(
        source,
        parsed,
        [
          {
            path: source.path,
            line: 1,
            reason: StaticSource.errorText(error),
            implementation: "Review the source conditions and translations, then author the final KDL manually.",
          },
        ],
      )
    }
  }
}
