open EncounterTimelineScenario
@module("$project/src/content/encounters/07-dt/raids/r12s/timeline.kdl?raw")
external authoredTimeline: string = "default"
type observation = TimelineRecordingCodec.observation
type recording = {@as("end_ms") endMs: float, observations: array<observation>}
type fixture = {recording: recording}
@module("$project/tests/fixtures/fflogs/r12s-p2-observations.json")
external recorded: fixture = "default"
let document = readDocument(authoredTimeline)
[0.0, 10949.0, 10951.0, 15941.0, 15942.0, 30000.0, 60000.0]->Array.forEach(joinMs =>
  check(
    "r12s-mid-combat",
    `waits for a unique anchor when joining the repeated P2 opening sequence at ${Driver.text(
        joinMs,
      )}`,
    () => {
      let observations =
        recorded.recording.observations
        ->Array.filter(row => row.atMs >= joinMs)
        ->Array.map(row => {...row, atMs: row.atMs -. joinMs})
      let start: observation = {
        atMs: 0.0,
        kind: "InCombat",
        fields: dict{"inGameCombat": "1", "isGameEntering": "0"},
      }
      let input: TimelineRecordingCodec.recording = {
        version: 1,
        endMs: recorded.recording.endMs -. joinMs,
        observations: [start]->Array.concat(observations),
      }
      let result = TimelineRecording.replayRecording(document.plan, input, input.endMs)
      equal(result.frame.awaitingSync, true)
      equal(result.frame.TimelineState.running, false)
      equal(result.events, [])
    },
  )
)
