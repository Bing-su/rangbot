type status =
  | @as("waitingForAct") WaitingForAct
  | @as("unavailable") Unavailable
  | @as("connecting") Connecting
  | @as("waiting") Waiting
  | @as("ready") Ready
  | @as("lost") Lost

let labelKey = status =>
  switch status {
  | WaitingForAct => "connection.waitingForAct"
  | Unavailable => "connection.unavailable"
  | Connecting => "connection.connecting"
  | Waiting => "connection.waiting"
  | Ready => "connection.ready"
  | Lost => "connection.lost"
  }

type observations = {
  connectingSince: option<float>,
  failed: bool,
  disconnected: bool,
  inputSource: option<string>,
  lostSource: option<string>,
  inputSequence: option<float>,
  hasSession: bool,
  hasHost: bool,
}

let status = (observed: observations) => {
  if observed.connectingSince->Option.isSome {
    Connecting
  } else if (
    observed.failed || (observed.disconnected && observed.lostSource == observed.inputSource)
  ) {
    Lost
  } else if !observed.hasSession {
    observed.hasHost ? Unavailable : WaitingForAct
  } else if observed.inputSequence->Option.isSome {
    Ready
  } else {
    Waiting
  }
}

let inputTimeoutMs = 3000.0

let canRetry = (pending, connectingSince, lastAttempt, now) =>
  pending &&
  connectingSince->Option.isNone &&
  switch lastAttempt {
  | None => true
  | Some(attempt) => now -. attempt >= inputTimeoutMs
  }

let timedOut = (lastInputAt, connectingSince, now) => {
  let expired = timestamp =>
    timestamp->Option.map(time => now -. time > inputTimeoutMs)->Option.getOr(false)
  expired(lastInputAt) || expired(connectingSince)
}
