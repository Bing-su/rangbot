@module("$project/tests/fixtures/cactbot/r1n.ts.txt?raw") external triggers: string = "default"
@module("$project/tests/fixtures/cactbot/r1n.txt?raw") external timeline: string = "default"
@module("smol-toml") external toml: string => unknown = "parse"
type row = {line: float, disposition: string, eventId: string}
type report = {rows: array<row>}

// This upstream fixture runs through conversion and validation without requiring generated live content.
Vitest.verify(
  "converts the R1N fixture and maps its loop seam without dropping source rows",
  () => {
    let sourcePath = "ui/raidboss/data/07-dt/raid/r1n"
    let generated = TimelineRenderer.convertTimeline(
      {path: sourcePath ++ ".txt", source: timeline},
      {path: sourcePath ++ ".ts", source: triggers},
      {title: "R1N fixture"},
    )
    let compiled = TimelineTranslations.resolveTimelineTranslations(
      generated.kdl,
      [ContentCatalog.read(generated.english), ContentCatalog.read(generated.korean)],
    )
    let document = TimelineDocument.read(Compiled(compiled))
    let row: ZodSchema.t<row> = ZodSchema.object({
      "line": ZodSchema.finiteNumber(),
      "disposition": ZodSchema.text(),
      "eventId": ZodSchema.text(),
    })
    let report: ZodSchema.t<report> = ZodSchema.object({"rows": ZodSchema.array(row)})
    let rows = ZodSchema.parse(report, toml(generated.sourceMap)).rows
    LogTest.equal(rows->Array.length, 101)
    LogTest.equal(rows->Array.map(row => row.line)->Set.fromArray->Set.size, 101)
    LogTest.equal(TimelinePlan.definitions(document)->Array.length, 96)
    LogTest.equal(
      rows->Array.filter(row => row.disposition == "next-loop-head"),
      [
        {
          "line": 144.0,
          "disposition": "next-loop-head",
          "eventId": "fight/main/loop/cycle/bloody-scratch-2728",
        },
      ],
    )
    LogTest.equal(rows->Array.filter(row => row.disposition == "wipe")->Array.length, 1)
  },
)
