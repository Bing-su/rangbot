type file
type rawCatalogs = ContentCatalog.catalogs
type entry = {id: string, catalogs: rawCatalogs}
type recording = {revision: string, encounterIds: array<string>, contentLanguage: string}
type schema
type input = {kind: string, elapsedMs: float}
type replayed = {input: input, frame: ReplayReport.frame}
type iterator
type iteration = {value: replayed, done?: bool}

@module("../../content/EncounterRegistry.res.js") external registry: array<entry> = "registry"
@module("../../engine/session/ReplayCodecs.res.js")
external recordingSchema: schema = "replayRecordingSchema"
@module("../../engine/Replay.res.js") @scope("replay")
external frames: (array<entry>, recording) => iterator = "recordingFrames"
let yieldToBrowser = BrowserTask.yieldToBrowser
external asTimelineRecording: recording => ReplayTimeline.recording = "%identity"

@send external parse: (schema, JSON.t) => recording = "parse"
@send external next: iterator => iteration = "next"
@send external close: iterator => unit = "return"
@get external frameState: ReplayReport.frame => ReplayTimeline.state = "state"
@send external readText: file => promise<string> = "text"
@get external fileName: file => string = "name"
@get external fileSize: file => int = "size"

type status = Empty | Running | Complete | Cancelled | Invalid | TooLarge
type playback = {timeline: ReplayTimeline.timeline, contentLanguage: string}
type snapshot = {
  status: status,
  request: int,
  fileName: string,
  report: ReplayReport.report,
  catalogs: ReplayCatalogs.t,
  recordedRevision: option<string>,
  playback: option<playback>,
}
type inspection = {
  load: file => promise<unit>,
  cancel: unit => unit,
  dispose: unit => unit,
  getSnapshot: unit => snapshot,
  subscribe: (unit => unit) => unit => unit,
}

let statusId = status =>
  switch status {
  | Empty => "empty"
  | Running => "running"
  | Complete => "complete"
  | Cancelled => "cancelled"
  | Invalid => "invalid"
  | TooLarge => "tooLarge"
  }

let empty = (request, status, fileName): snapshot => {
  status,
  request,
  fileName,
  report: ReplayReport.emptyInspection(),
  catalogs: Map.make(),
  recordedRevision: None,
  playback: None,
}

let create = (): inspection => {
  let version = ref(0)
  let snapshot = ref(empty(0, Empty, ""))
  let listeners = Set.make()
  let publish = update => {
    snapshot := update(snapshot.contents)
    listeners->Set.forEach(listener => listener())
  }
  let active = request => request == version.contents

  let scan = async (recording, request) => {
    let report = ReplayReport.createReplayInspection()
    let timeline = recording->asTimelineRecording->ReplayTimeline.collectReplayTimeline
    let stream = frames(registry, recording)
    let continuing = ref(true)
    let index = ref(0)
    let progress = () => {
      if active(request) {
        publish(snapshot => {...snapshot, report: report.snapshot()})
      }
    }
    let failed = try {
      while continuing.contents && active(request) {
        let event = next(stream)
        if event.done == Some(true) {
          continuing := false
        } else {
          let {input, frame} = event.value
          // Record source loss independently from observation gaps reported by the engine.
          report.append(frame, input.kind == "sourceLost")
          timeline.append(frameState(frame), input.elapsedMs)
          index := index.contents + 1
          if mod(index.contents, 100) == 0 {
            progress()
            await yieldToBrowser()
          }
        }
      }
      None
    } catch {
    | error => Some(error)
    }
    close(stream)
    progress()
    switch failed {
    | Some(error) => throw(error)
    | None => active(request) ? timeline.finish() : None
    }
  }

  let inspect = async (recording, request) => {
    publish(snapshot => {...snapshot, recordedRevision: Some(recording.revision)})
    let prepared = await registry
    ->Array.filter(entry => recording.encounterIds->Array.includes(entry.id))
    ->Array.map(async entry => {
      let catalog = await ContentRuntime.createI18n(recording.contentLanguage, entry.catalogs)
      (entry.id, catalog)
    })
    ->Promise.all
    if active(request) {
      publish(snapshot => {...snapshot, catalogs: Map.fromArray(prepared)})
      let timeline = await scan(recording, request)
      if active(request) {
        let playback =
          timeline->Option.map(timeline => {timeline, contentLanguage: recording.contentLanguage})
        publish(snapshot => {...snapshot, status: Complete, playback})
      }
    }
  }

  let load = async file => {
    version := version.contents + 1
    let request = version.contents
    publish(_ => empty(request, Running, fileName(file)))
    try {
      if file->fileSize > 20_000_000 {
        publish(snapshot => {...snapshot, status: TooLarge})
      } else {
        let text = await readText(file)
        if active(request) {
          await inspect(parse(recordingSchema, JSON.parseOrThrow(text)), request)
        }
      }
    } catch {
    | _ =>
      if active(request) {
        publish(snapshot => {...snapshot, status: Invalid})
      }
    }
  }

  {
    load,
    cancel: () => {
      version := version.contents + 1
      publish(snapshot => {...snapshot, status: Cancelled})
    },
    dispose: () => version := version.contents + 1,
    getSnapshot: () => snapshot.contents,
    subscribe: listener => {
      listeners->Set.add(listener)
      () => listeners->Set.delete(listener)->ignore
    },
  }
}
