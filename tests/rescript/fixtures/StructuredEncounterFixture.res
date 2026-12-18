@module("$project/tests/fixtures/structured-timeline.kdl?raw")
external source: string = "default"

type severity = | @as("alert") Alert
type cue = {
  beforeMs: float,
  delayMs?: float,
  entryId: string,
  messageKey: string,
  severity?: severity,
  outputId?: string,
  speechKey?: string,
}
type encounter = {timeline: string, timelineTriggers: array<cue>, zoneId: string}
type fixture = {catalogs: ContentCatalog.sources, encounter: encounter}

let fixture: fixture = {
  // Stable fixture labels keep browser expectations independent of production catalogs.
  catalogs: {
    en: `[messages]
openingWarning = "Opening soon"
leftWarning = "Left soon"
rootWarning = "Checkpoint soon"
pulseWarning = "Pulse soon"
[timeline]
'^Fight checkpoint$' = 'Fight checkpoint'
'^Opening attack$' = 'Opening attack'
'^Left attack$' = 'Left attack'
'^Right attack$' = 'Right attack'
'^Convergence$' = 'Convergence'
'^Pulse$' = 'Pulse'`,
    ko: `[messages]
openingWarning = "곧 첫 공격"
leftWarning = "곧 왼쪽 공격"
rootWarning = "곧 기준점"
pulseWarning = "곧 파동"
[timeline]
'^Fight checkpoint$' = '전투 기준점'
'^Opening attack$' = '첫 공격'
'^Left attack$' = '왼쪽 공격'
'^Right attack$' = '오른쪽 공격'
'^Convergence$' = '합류'
'^Pulse$' = '파동'`,
  },
  encounter: {
    timeline: source,
    timelineTriggers: [
      {
        beforeMs: 1000.0,
        delayMs: 500.0,
        entryId: "opening/main/opening",
        messageKey: "openingWarning",
        severity: Alert,
      },
      {
        beforeMs: 0.0,
        delayMs: 3000.0,
        entryId: "opening/main/order/left/left",
        messageKey: "leftWarning",
      },
      {beforeMs: 1000.0, entryId: "root", messageKey: "rootWarning"},
      {
        beforeMs: 500.0,
        delayMs: 200.0,
        entryId: "cycle/main/loop/repeat/pulse",
        messageKey: "pulseWarning",
      },
    ],
    zoneId: "123",
  },
}
