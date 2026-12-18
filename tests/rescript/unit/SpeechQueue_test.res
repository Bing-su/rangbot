type event
type constructor
type mock
type clock
type service = {speak: Speech.utterance => unit, cancel: unit => unit}
type observations = {
  spoken: array<Speech.utterance>,
  cancelled: ref<int>,
  errors: ref<int>,
  states: array<Speech.status>,
}
@val external eventTarget: constructor = "EventTarget"
@val external performance: clock = "performance"
@new external event: string => event = "Event"
@send external dispatch: (Speech.utterance, event) => bool = "dispatchEvent"
@module("vite-plus/test") @scope("vi") external spy: (clock, string) => mock = "spyOn"
@send external value: (mock, float) => mock = "mockReturnValue"
@module("vite-plus/test") @scope("vi") external fakeTimers: unit => unit = "useFakeTimers"
@module("vite-plus/test") @scope("vi") external realTimers: unit => unit = "useRealTimers"
@module("vite-plus/test") @scope("vi") external advance: int => unit = "advanceTimersByTime"
@module("vite-plus/test") @scope("vi") external restoreMocks: unit => unit = "restoreAllMocks"
@module("vite-plus/test") @scope("vi") external restoreGlobals: unit => unit = "unstubAllGlobals"
@module("vite-plus/test") @scope("vi") external stub: (string, 'value) => unit = "stubGlobal"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"

let equal = LogTest.equal
let setup = () => {
  let state: observations = {spoken: [], cancelled: ref(0), errors: ref(0), states: []}
  let synthesis: service = {
    speak: utterance => state.spoken->Array.push(utterance)->ignore,
    cancel: () => state.cancelled := state.cancelled.contents + 1,
  }
  stub("SpeechSynthesisUtterance", eventTarget)
  stub("speechSynthesis", synthesis)
  state
}
let speak = (state, title, owner, ~expiresAt=?, ~track=false, ()) => {
  let onStatus = status => state.states->Array.push(status)->ignore
  Speech.speak(
    title,
    "en",
    {
      owner: Some(owner),
      ?expiresAt,
      onError: () => state.errors := state.errors.contents + 1,
      onStatus: ?(track ? Some(onStatus) : None),
    },
  )
}
let first = (state, name) => EncounterScenario.at(state.spoken, 0)->dispatch(event(name))->ignore
let last = state => state.states->Array.at(-1)
afterEach(() => {
  Speech.cancel()
  restoreMocks()
  realTimers()
  restoreGlobals()
})

Vitest.verify(
  "does not start an announcement after its validity expires during voice startup",
  () => {
    fakeTimers()
    let clock = spy(performance, "now")->value(0.0)
    let state = setup()
    speak(state, "Outdated callout", "old", ~expiresAt=1000.0, ~track=true, ())
    clock->value(1500.0)->ignore
    first(state, "start")
    equal(state.cancelled.contents, 1)
    equal(last(state), Some(Speech.Expired))
    equal(state.errors.contents, 0)
  },
)

Vitest.verify(
  "expires a pending voice startup at its deadline and continues the next valid callout",
  () => {
    fakeTimers()
    let clock = spy(performance, "now")->value(0.0)
    let state = setup()
    speak(state, "Old", "old", ~expiresAt=1000.0, ~track=true, ())
    speak(state, "Next", "next", ~expiresAt=5000.0, ())
    clock->value(1000.0)->ignore
    advance(1000)
    equal(last(state), Some(Speech.Expired))
    equal(state.spoken->Array.length, 2)
    equal(state.errors.contents, 0)
  },
)

Vitest.verify(
  "drops expired queued speech and removes only a retracted owner's pending callout",
  () => {
    let state = setup()
    speak(state, "First", "first", ())
    speak(state, "Expired", "expired", ~expiresAt=0.0, ~track=true, ())
    speak(state, "Retracted", "retracted", ())
    speak(state, "Last", "last", ())
    Speech.cancelOwner("retracted")
    first(state, "end")
    equal(state.spoken->Array.length, 2)
    equal(last(state), Some(Speech.Expired))
    equal(state.errors.contents, 0)
  },
)

Vitest.verify(
  "reports a speech service that never starts instead of silently losing the request",
  () => {
    fakeTimers()
    let state = setup()
    speak(state, "Callout", "callout", ~track=true, ())
    advance(3000)
    equal(state.errors.contents, 1)
    equal(last(state), Some(Speech.Failed))
  },
)

Vitest.verify("plays consecutive callouts in order without cancelling the earlier one", () => {
  let state = setup()
  speak(state, "First", "first", ())
  speak(state, "Second", "second", ())
  equal(state.cancelled.contents, 0)
  equal(state.spoken->Array.length, 1)
  first(state, "end")
  equal(state.spoken->Array.length, 2)
})

Vitest.verify("cancels the requested owner and continues other queued alerts", () => {
  let state = setup()
  speak(state, "Left", "left", ())
  speak(state, "Right", "right", ())
  Speech.cancelOwner("left")
  equal(state.cancelled.contents, 1)
  Speech.cancelOwner("right")
  Speech.cancelOwner("right")
  equal(state.cancelled.contents, 2)
})

Vitest.verify("releases a stalled voice at expiry and ignores its late terminal events", () => {
  fakeTimers()
  let clock = spy(performance, "now")->value(0.0)
  let state = setup()
  speak(state, "Old phase", "old", ~expiresAt=4000.0, ~track=true, ())
  speak(state, "Next phase", "next", ~expiresAt=7000.0, ~track=true, ())
  first(state, "start")
  clock->value(3000.0)->ignore
  advance(3000)
  equal(state.spoken->Array.length, 1)
  clock->value(4000.0)->ignore
  advance(1000)
  equal(state.cancelled.contents, 1)
  equal(state.spoken->Array.length, 2)
  first(state, "error")
  first(state, "end")
  equal(last(state), Some(Speech.Expired))
  equal(state.errors.contents, 0)
  EncounterScenario.at(state.spoken, 1)->dispatch(event("end"))->ignore
  equal(last(state), Some(Speech.Ended))
  equal(Speech.canPreview(), true)
})

Vitest.verify("removes every closed owner before starting the next surviving voice", () => {
  let state = setup()
  speak(state, "Active", "encounter", ~track=true, ())
  speak(state, "Queued", "phase", ~track=true, ())
  speak(state, "Retracted", "keyed", ~track=true, ())
  speak(state, "Retained", "territory", ())
  Speech.cancelOwners(["encounter", "phase", "keyed"]->Set.fromArray)
  equal(state.spoken->Array.length, 2)
  equal(state.cancelled.contents, 1)
  equal(state.states->Array.filter(status => status == Speech.Cancelled)->Array.length, 3)
})

@module("vite-plus/test") @scope("vi") external timerCount: unit => int = "getTimerCount"
let brokenUtterance: constructor = %raw(`(class {
  addEventListener() { throw new Error("Speech service unavailable"); }
})`)

Vitest.verify("a failed voice setup leaves no deadline and permits the next request", () => {
  fakeTimers()
  let state = setup()
  stub("SpeechSynthesisUtterance", brokenUtterance)
  speak(state, "Unavailable", "old", ~track=true, ())
  equal(last(state), Some(Speech.Failed))
  equal(timerCount(), 0)
  stub("SpeechSynthesisUtterance", eventTarget)
  speak(state, "Next", "next", ~track=true, ())
  equal(state.spoken->Array.length, 1)
})
