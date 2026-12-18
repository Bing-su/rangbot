type layout = {
  group: string,
  family: string,
  opcode: int,
  minimumPayloadBytes: int,
  actualPayloadBytes: Nullable.t<int>,
  lengthMismatches: float,
  lastMismatchBytes: Nullable.t<int>,
  received: float,
  produced: float,
  decodeRejected: float,
  queueRejected: float,
}
type sample = {family: string, captureOnly: bool, matching: float, mismatched: float}
type inventory = {
  status: string,
  build: Nullable.t<string>,
  region: Nullable.t<string>,
  groups: array<string>,
  captureOnlyGroups: array<string>,
  layouts: Nullable.t<array<layout>>,
  samples: array<sample>,
}
type sampleCount = {matching: float, mismatched: float}
type summary = {healthy: int, unseen: int, issues: int}

type status =
  | Mismatch
  | Rejected
  | DeliveryFailed
  | Unseen
  | Partial
  | NoOutput
  | Healthy
  | CaptureOnly
  | Unsupported

let statusId = status =>
  switch status {
  | Mismatch => "mismatch"
  | Rejected => "rejected"
  | DeliveryFailed => "deliveryFailed"
  | Unseen => "unseen"
  | Partial => "partial"
  | NoOutput => "noOutput"
  | Healthy => "healthy"
  | CaptureOnly => "captureOnly"
  | Unsupported => "unsupported"
  }

let issue = status =>
  switch status {
  | Mismatch | Rejected | DeliveryFailed => true
  | _ => false
  }

type row = {
  group: string,
  layouts: array<layout>,
  received: float,
  status: status,
  samples: array<sample>,
  sampleCount: sampleCount,
}

type start = {build: string, region: string, groups: array<string>}

@module("../../host/HostClient.res.js") @scope("hostClient")
external subscribe: (inventory => unit, string => unit) => unit => unit = "listenPacketCapture"
@module("../../host/HostClient.res.js") @scope("hostClient")
external command: string => bool = "requestPacketCapture"
@module("../../host/HostClient.res.js") @scope("hostClient")
external start: start => bool = "requestPacketCapture"

let layoutStatus = layout =>
  if layout.lengthMismatches > 0.0 {
    Mismatch
  } else if layout.decodeRejected > 0.0 {
    Rejected
  } else if layout.queueRejected > 0.0 {
    DeliveryFailed
  } else if layout.received == 0.0 {
    Unseen
  } else if layout.produced > 0.0 {
    Healthy
  } else {
    NoOutput
  }

let groupStatus = (layouts, received) => {
  if layouts->Array.length == 0 {
    Unsupported
  } else {
    let statuses = layouts->Array.map(layoutStatus)
    switch [Mismatch, Rejected, DeliveryFailed]->Array.find(status =>
      statuses->Array.includes(status)
    ) {
    | Some(issue) => issue
    | None if received == 0.0 => Unseen
    | None if statuses->Array.includes(Unseen) => Partial
    | None if statuses->Array.includes(NoOutput) => NoOutput
    | None => Healthy
    }
  }
}

let rows = (inventory: inventory) => {
  let layouts = inventory.layouts->Nullable.toOption->Option.getOr([])
  // Keep the host's inventory order while counters change.
  inventory.groups->Array.map(group => {
    let layouts = layouts->Array.filter(layout => layout.group == group)
    let received = layouts->Array.reduce(0.0, (count, layout) => count +. layout.received)
    let samples =
      inventory.samples->Array.filter(sample =>
        sample.family == group || layouts->Array.some(layout => layout.family == sample.family)
      )
    let sampleCount: sampleCount = samples->Array.reduce({matching: 0.0, mismatched: 0.0}, (
      count,
      sample,
    ) => {
      matching: count.matching +. sample.matching,
      mismatched: count.mismatched +. sample.mismatched,
    })
    {
      group,
      layouts,
      received,
      status: inventory.captureOnlyGroups->Array.includes(group)
        ? CaptureOnly
        : groupStatus(layouts, received),
      samples,
      sampleCount,
    }
  })
}

let summary = (rows): summary => {
  healthy: rows->Array.filter(row => row.status == Healthy)->Array.length,
  unseen: rows->Array.filter(row => row.status == Unseen || row.status == Partial)->Array.length,
  issues: rows->Array.filter(row => issue(row.status))->Array.length,
}

let retainsSelection = (previous: option<inventory>, next: inventory) =>
  previous
  ->Option.map(previous =>
    previous.build == next.build &&
    previous.region == next.region &&
    next.layouts->Nullable.toOption->Option.isSome
  )
  ->Option.getOr(false)

let startCapture = (inventory: option<inventory>, groups) =>
  switch inventory {
  | Some(inventory) if groups->Array.length > 0 =>
    switch (inventory.build->Nullable.toOption, inventory.region->Nullable.toOption) {
    | (Some(build), Some(region)) if build != "" && region != "" =>
      Some(start({build, region, groups}))
    | _ => None
    }
  | _ => None
  }
