open DiagnosticEvidence

type check =
  | @as("connection") Connection
  | @as("input") Input
  | @as("packets") Packets
  | @as("overlay") Overlay
  | @as("audio") Audio
  | @as("lifecycle") Lifecycle
  | @as("settings") Settings

external name: check => string = "%identity"

module Host = HostProbeFields
type observations = LiveConnection.observations
type size = HostClient.size
type schema
type verdict = {success: bool}
type constructor

@get external evidence: HostClient.probe => option<Host.evidence> = "evidence"
@get external probeStatus: HostClient.probe => string = "status"
@module("zod") @scope("z") external functionSchema: unit => schema = "function"
@send external safeParse: (schema, constructor) => verdict = "safeParse"
@val @scope("globalThis") external utteranceConstructor: constructor = "SpeechSynthesisUtterance"
@val @scope("globalThis") external audioConstructor: constructor = "Audio"

let checks = [Connection, Input, Packets, Overlay, Audio, Lifecycle, Settings]

let connection = probe => {
  let status = probeStatus(probe)
  let verdict = switch status {
  | "received" => Passed
  | "unavailable" => Unavailable
  | _ => Failed
  }
  [live("connection.webview", verdict, "PROBE_" ++ String.toUpperCase(status), None)]
}

let input = (host: option<Host.evidence>, observed: observations) => {
  let current =
    host->Option.mapOr(false, host => sameSource(host.inputSource, observed.inputSource))
  let sequence = current ? observed.inputSequence : None
  let receipt = if current {
    sequence->Option.isSome ? Passed : Pending
  } else {
    Unavailable
  }
  let attached = host->Option.mapOr(false, host => host.processSubscribed)
  let versions = (field: Host.evidence => Null.t<string>) =>
    host->Option.mapOr(Null.null, field)->nullableText
  [
    live(
      "input.subscription",
      attached ? Passed : Unavailable,
      "PROCESS_SUBSCRIPTION",
      Some(
        dict{
          "attached": flag(attached),
          "gameBuild": versions(host => host.gameBuild),
          "region": versions(host => host.region),
        },
      ),
    ),
    live(
      "input.engine-receipt",
      receipt,
      "ENGINE_INPUT",
      Some(dict{"sequence": optionalNumber(sequence)}),
    ),
  ]
}

let overlay = (host: option<Host.evidence>, expected: option<size>) => {
  let timeline = DiagnosticSamples.sourceLoss()
  switch host {
  | None => [timeline, live("overlay.window", Unavailable, "HOST_UNAVAILABLE", None)]
  | Some(host) =>
    let actual = Some(
      dict{
        "width": nullableNumber(host.overlayWidth),
        "height": nullableNumber(host.overlayHeight),
      },
    )
    let scale = switch expected {
    | Some(expected) =>
      let dimensions: SurfacePosition.size = {
        width: Float.fromInt(expected.width),
        height: Float.fromInt(expected.height),
      }
      let matches =
        Null.toOption(host.overlayWidth) == Some(dimensions.width) &&
          Null.toOption(host.overlayHeight) == Some(dimensions.height)
      let status = host.overlayReady ? matches ? Passed : Failed : Unavailable
      {
        ...live("overlay.scale", status, "NATIVE_SCALE", actual),
        expected: DiagnosticSamples.size(dimensions)->json,
      }
    | None => live("overlay.scale", Unavailable, "NATIVE_SCALE", actual)
    }
    let position = switch host.overlayPositionVisible->Null.toOption {
    | Some(true) => Passed
    | Some(false) => Failed
    | None => Unavailable
    }
    [
      timeline,
      live("overlay.window", host.overlayReady ? Passed : Failed, "NATIVE_WINDOW", actual),
      scale,
      live(
        "overlay.frame-receipt",
        host.overlayFrameSequence->Null.toOption->Option.isSome ? Passed : Pending,
        "NATIVE_FRAME",
        Some(dict{"sequence": nullableNumber(host.overlayFrameSequence)}),
      ),
      live("overlay.game-display", host.overlayReady ? Manual : Unavailable, "GAME_DISPLAY", None),
      live(
        "overlay.position",
        position,
        "NATIVE_POSITION",
        Some(dict{"visible": nullableFlag(host.overlayPositionVisible)}),
      ),
    ]
  }
}

let lifecycle = (host: option<Host.evidence>, observed: observations) => {
  let loss = host->Option.mapOr(Null.null, host => host.gameSourceLost)
  let active = host->Option.mapOr(Null.null, host => host.inputSource)
  let lossMatches = sameSource(loss, observed.lostSource)
  let activeMatches = sameSource(active, observed.inputSource)
  let gameLoss = observed.disconnected && lossMatches
  let disconnected = gameLoss ? Passed : Manual
  let reconnected = gameLoss && observed.recovered && activeMatches ? Passed : Manual
  let status = available => host->Option.isNone ? Unavailable : available
  // Reports contain correlation results without exposing game source identifiers.
  [
    live(
      "lifecycle.disconnect",
      status(disconnected),
      "OBSERVE_DISCONNECT",
      Some(
        dict{
          "browserClearedOnLoss": flag(observed.disconnected),
          "hostObservedGameLoss": flag(loss->Null.toOption->Option.isSome),
          "lossSourceMatches": flag(lossMatches),
        },
      ),
    ),
    live(
      "lifecycle.reconnect",
      status(reconnected),
      "OBSERVE_RECONNECT",
      Some(
        dict{
          "receivedFromNewSource": flag(observed.recovered),
          "activeSourceMatches": flag(activeMatches),
          "latestGameInputSequence": optionalNumber(observed.inputSequence),
        },
      ),
    ),
    live("lifecycle.act-reenable", status(Manual), "ACT_REENABLE", None),
  ]
}

let audio = host =>
  switch host {
  | None => [live("audio.output", Unavailable, "HOST_UNAVAILABLE", None)]
  | Some(_) =>
    let constructor = functionSchema()
    let speech = Speech.available() && safeParse(constructor, utteranceConstructor).success
    let sound = safeParse(constructor, audioConstructor).success
    [
      live(
        "audio.api",
        sound && speech ? Passed : Unavailable,
        "AUDIO_API",
        Some(
          dict{
            "sound": flag(sound),
            "speech": flag(speech),
          },
        ),
      ),
      live("audio.output", Manual, "AUDIBLE_OUTPUT", None),
    ]
  }

let collect = (check, probe, observed, size) => {
  let host = probeStatus(probe) == "received" ? evidence(probe) : None
  switch check {
  | Connection => connection(probe)
  | Input => input(host, observed)
  | Packets => PacketDiagnostics.collect(host, observed)
  | Overlay => overlay(host, size)
  | Audio => audio(host)
  | Lifecycle => lifecycle(host, observed)
  | Settings => [
      DiagnosticSamples.settings(),
      live("settings.restart", host->Option.isNone ? Unavailable : Manual, "ACT_RESTART", None),
    ]
  }
}

let environment = (host: option<Host.evidence>): HostVersions.versions => {
  let version = field =>
    host
    ->Option.flatMap(host => field(host)->Null.toOption)
    ->Option.mapOr(Nullable.null, Nullable.make)
  {
    actVersion: version(host => host.actVersion),
    gameBuild: version(host => host.gameBuild),
    pluginVersion: version(host => host.pluginVersion),
    region: version(host => host.region),
  }
}
