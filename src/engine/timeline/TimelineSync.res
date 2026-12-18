type destination = {
  definitionId: string,
  clockId: string,
  originMs: float,
  endMs: float,
  sourceOffset: float,
  signalOrder: int,
}

type selection = NoMatch | ClockConflict | Correct({destination: destination})

let precedes = (candidate, previous) => {
  if candidate.endMs != previous.endMs {
    candidate.endMs < previous.endMs
  } else if candidate.sourceOffset != previous.sourceOffset {
    candidate.sourceOffset < previous.sourceOffset
  } else {
    candidate.signalOrder < previous.signalOrder
  }
}

let select = candidates =>
  switch candidates->Array.get(0) {
  | None => NoMatch
  | Some(first) if candidates->Array.some(item => item.clockId != first.clockId) => ClockConflict
  | Some(first) => {
      // Preserve each correction's first position even if a later declaration
      // improves its priority. A complete tie follows expansion order.
      let corrections = Map.make()
      candidates->Array.forEach(candidate => {
        switch corrections->Map.get(candidate.originMs) {
        | Some(previous) if !precedes(candidate, previous) => ()
        | _ => corrections->Map.set(candidate.originMs, candidate)
        }
      })
      let best = ref(first)
      corrections->Map.forEach(candidate => {
        if precedes(candidate, best.contents) {
          best := candidate
        }
      })
      Correct({destination: best.contents})
    }
  }
