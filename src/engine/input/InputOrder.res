// The protocol validates nonnegative safe integers. Keep the wire representation
// because ReScript int arithmetic would truncate the host's counters to 32 bits.
type cursor = {sequence: option<float>, elapsedMs: float}

type observation = {sequence: float, elapsedMs: float}

type order = Ordered | Gap | SequenceRegression | ClockRegression

let classify = (previous: cursor, current: observation) =>
  switch previous.sequence {
  | Some(last) if current.sequence <= last => SequenceRegression
  | _ if current.elapsedMs < previous.elapsedMs => ClockRegression
  | Some(last) if current.sequence -. last > 1.0 => Gap
  | _ => Ordered
  }

// Recordings preserve gaps, and direct scenarios can omit unrelated records.
let regressed = (previous, current) =>
  switch classify(previous, current) {
  | ClockRegression | SequenceRegression => true
  | Ordered | Gap => false
  }
