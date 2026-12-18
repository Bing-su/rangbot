open DiagnosticEvidence

module Host = HostProbeFields

let delivery = (family: Host.packetFamily, observed: option<LiveConnection.observations>) => {
  let last = family.lastSequence
  let first = family.firstSequence
  let rejected = observed->Option.flatMap(value => value.rejectedSequence)
  let processed = observed->Option.flatMap(value => value.processedThrough)
  let processedFrom = observed->Option.flatMap(value => value.firstProcessed)
  let (status, code) = if family.queueRejected > 0.0 {
    (Failed, "PACKET_QUEUE_REJECTED")
  } else {
    switch (Null.toOption(first), Null.toOption(last)) {
    | (Some(first), Some(last))
      if rejected->Option.mapOr(false, sequence => sequence >= first && sequence <= last) => (
        Failed,
        "PACKET_ENGINE_REJECTED",
      )
    | (Some(first), Some(last))
      if processedFrom->Option.mapOr(false, sequence => first >= sequence) &&
        processed->Option.mapOr(false, sequence => last <= sequence) => (
        Passed,
        "PACKET_ENGINE_RECEIVED",
      )
    | _ => (Pending, "PACKET_DELIVERY_PENDING")
    }
  }
  let actual = dict{
    "firstSequence": nullableNumber(first),
    "queued": number(family.queued),
    "queueRejected": number(family.queueRejected),
    "sequence": nullableNumber(last),
  }
  {...live("packets.deliver." ++ family.family, status, code, Some(actual)), stage: "deliver"}
}

let decode = (family: Host.packetFamily, current) => {
  let (status, code) = if family.lengthMismatches > 0.0 {
    (Failed, "PACKET_LENGTH_MISMATCH")
  } else if family.decodeRejected > 0.0 {
    (Failed, "PACKET_PAYLOAD_REJECTED")
  } else if !current {
    (Unavailable, "PACKET_SOURCE_UNAVAILABLE")
  } else if family.produced > 0.0 {
    (Passed, "PACKET_DECODED")
  } else {
    (Pending, family.received == 0.0 ? "PACKET_NOT_OBSERVED" : "PACKET_NO_OUTPUT")
  }
  let payload = switch family.lastMismatchBytes->Null.toOption {
  | Some(value) => number(value)
  | None => nullableNumber(family.actualPayloadBytes)
  }
  let actual = dict{
    "actualPayloadBytes": payload,
    "family": text(family.family),
    "decodeRejected": number(family.decodeRejected),
    "lengthMismatches": number(family.lengthMismatches),
    "noOutput": number(family.noOutput),
    "opcode": number(family.opcode),
    "produced": number(family.produced),
    "received": number(family.received),
  }
  {
    ...live("packets.decode." ++ family.family, status, code, Some(actual)),
    expected: json(dict{"minimumPayloadBytes": number(family.minimumPayloadBytes)}),
    stage: "decode",
    logIds: hostLog(family.decodeLogId),
  }
}

external replayEvidence: Host.replay => values = "%identity"

let captureReplay = (host: Host.evidence) => {
  let report = (status, code, actual) => {
    ...live("packets.capture-replay", status, code, actual),
    mode: "sample",
  }
  if host.replayStatus == "Failed" {
    report(Failed, "CAPTURE_INVALID", None)
  } else {
    switch host.replayEvidence->Null.toOption {
    | None =>
      let status = host.replayStatus == "Running" ? Pending : Manual
      report(status, "CAPTURE_SELECT_FILE", None)
    | Some(evidence) =>
      let actual = Some(replayEvidence(evidence))
      if !evidence.profileMatched {
        report(Unavailable, "CAPTURE_PROFILE_UNAVAILABLE", actual)
      } else if evidence.rejected > 0.0 || evidence.lengthMismatch > 0.0 {
        report(Failed, "CAPTURE_DECODE_REJECTED", actual)
      } else if evidence.truncated > 0.0 {
        report(Pending, "CAPTURE_PARTIAL", actual)
      } else {
        report(evidence.produced > 0.0 ? Passed : Pending, "CAPTURE_REPLAYED", actual)
      }
    }
  }
}

let capture = (host: Host.evidence) => {
  let actual = Some(dict{"captureStatus": text(host.captureStatus)})
  let save = if host.captureStatus == "SaveFailed" {
    Failed
  } else if host.captureSaved {
    Passed
  } else {
    Manual
  }
  [
    live("packets.capture-start", host.captureStarted ? Passed : Manual, "CAPTURE_START", actual),
    live("packets.capture-stop", host.captureStopped ? Passed : Manual, "CAPTURE_STOP", actual),
    live("packets.capture-save", save, "CAPTURE_SAVE", actual),
    captureReplay(host),
  ]
}

let continuity = (host: Host.evidence, observed: option<LiveConnection.observations>) => {
  let recovered =
    observed->Option.mapOr(false, observed =>
      observed.recovered &&
      sameSource(host.gameSourceLost, observed.lostSource) &&
      host.packetCallbacks > 0.0
    )
  let header = if host.packetInvalidFrames > 0.0 {
    Failed
  } else {
    switch observed {
    | None => Unavailable
    | Some(_) => host.packetHeaderChecks > 0.0 ? Passed : Pending
    }
  }
  let territory = switch observed {
  | None => Unavailable
  | Some(_) => host.territoryResets > 0.0 ? Passed : Pending
  }
  [
    live(
      "packets.frame-header",
      header,
      "PACKET_FRAME_HEADER",
      Some(
        dict{
          "checked": number(host.packetHeaderChecks),
          "invalid": number(host.packetInvalidFrames),
        },
      ),
    ),
    live("packets.reconnect", recovered ? Passed : Manual, "OBSERVE_PACKET_RECONNECT", None),
    live(
      "packets.territory-reset",
      territory,
      "TERRITORY_RESET",
      Some(
        dict{
          "resets": number(host.territoryResets),
        },
      ),
    ),
  ]
}

external profileName: Host.profile => string = "%identity"

let collect = (host: option<Host.evidence>, observed: LiveConnection.observations) =>
  switch host {
  | None => [live("packets.subscription", Unavailable, "HOST_UNAVAILABLE", None)]
  | Some(host) =>
    let profile = switch host.packetProfile {
    | Active => Passed
    | WaitingForBuild => Pending
    | Host.ProfileUnavailable | Host.Unavailable => Unavailable
    }
    let current = sameSource(host.inputSource, observed.inputSource)
    let receipt = current ? Some(observed) : None
    let subscription = if host.packetSubscribed {
      Passed
    } else if host.packetAttachFailures > 0.0 {
      Failed
    } else {
      Unavailable
    }
    let reception = if host.packetSubscribed && current {
      host.packetCallbacks > 0.0 ? Passed : Pending
    } else {
      Unavailable
    }
    let families =
      host.packetFamilies->Array.flatMap(family => [
        decode(family, current),
        delivery(family, receipt),
      ])
    let unavailable =
      host.unsupportedFamilies->Array.map(family =>
        live("packets.decode." ++ family, Unavailable, "PACKET_PROFILE_FAMILY_UNAVAILABLE", None)
      )
    [
      {
        ...live(
          "packets.subscription",
          subscription,
          "PACKET_SUBSCRIPTION",
          Some(
            dict{
              "attached": flag(host.packetSubscribed),
              "attempts": number(host.packetAttachAttempts),
              "failures": number(host.packetAttachFailures),
            },
          ),
        ),
        logIds: hostLog(host.packetAttachLogId),
      },
      live(
        "packets.profile",
        profile,
        host.packetProfileIssue->Null.toOption->Option.getOr("PACKET_PROFILE"),
        Some(dict{"profile": text(profileName(host.packetProfile))}),
      ),
      live(
        "packets.receive",
        reception,
        "PACKET_CALLBACKS",
        Some(
          dict{
            "received": number(host.packetCallbacks),
          },
        ),
      ),
      ...continuity(host, receipt),
      ...families,
      ...unavailable,
      ...capture(host),
    ]
  }
