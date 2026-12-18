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
  load: RecordingFile.t => promise<unit>,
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

  let scan = async (entries, recording, request) => {
    let report = ReplayReport.createReplayInspection()
    let stream = Replay.openRecording(EncounterRegistry.routes(entries), recording)
    let timeline = ReplayTimeline.collectReplayTimeline(stream.inputs)
    let continuing = ref(true)
    let index = ref(0)
    let progress = () => {
      if active(request) {
        publish(snapshot => {...snapshot, report: report.snapshot()})
      }
    }
    let failed = try {
      while continuing.contents && active(request) {
        switch stream.next() {
        | None => continuing := false
        | Some({input, frame}) =>
          // Record source loss independently from observation gaps reported by the engine.
          report.append(frame, input.kind == "sourceLost")
          timeline.append(frame.state, input.elapsedMs)
          index := index.contents + 1
          if mod(index.contents, 100) == 0 {
            progress()
            await BrowserTask.yieldToBrowser()
          }
        }
      }
      None
    } catch {
    | error => Some(error)
    }
    progress()
    switch failed {
    | Some(error) => throw(error)
    | None => active(request) ? timeline.finish() : None
    }
  }

  let inspect = async (recording: ReplayRecording.recording, request) => {
    publish(snapshot => {...snapshot, recordedRevision: Some(recording.revision)})
    let ids = Set.fromArray(recording.encounterIds)
    let entries = EncounterRegistry.registry->Array.filter(entry => ids->Set.has(entry.id))
    let prepared = await entries
    ->Array.map(async entry => {
      let catalog = await ContentRuntime.createI18n(recording.contentLanguage, entry.catalogs)
      (entry.id, catalog)
    })
    ->Promise.all
    if active(request) {
      publish(snapshot => {...snapshot, catalogs: Map.fromArray(prepared)})
      let timeline = await scan(entries, recording, request)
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
    publish(_ => empty(request, Running, RecordingFile.name(file)))
    try {
      if RecordingFile.tooLarge(file) {
        publish(snapshot => {...snapshot, status: TooLarge})
      } else {
        let text = await RecordingFile.readText(file)
        if active(request) {
          await inspect(ReplayRecording.read(Replay.raw(JSON.parseOrThrow(text))), request)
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
