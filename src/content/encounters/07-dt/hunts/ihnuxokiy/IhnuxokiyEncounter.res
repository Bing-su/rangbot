open EncounterDefinition

type state = {stock: Null.t<string>, side: Null.t<string>}
type abilityEvent = {abilityId: string}
type abilityContext = {state: state, event: abilityEvent}
type marchContext = {...targetedEffectContext, state: state}

@val @scope("Math") external floor: float => float = "floor"

let isMarchTarget = (context: marchContext) => isEffectTarget((context :> targetedEffectContext))
let firstStep = DawntrailMarch.longitudinal
let sideStep = DawntrailMarch.lateral

let source = "Ihnuxokiy"
let initialState = () => {stock: Null.null, side: Null.null}
let remainingWholeSecondsMs = (durationMs, leadMs) =>
  ReactionTiming.remaining(floor(durationMs /. 1000.0) *. 1000.0, leadMs)

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-ihnuxokiy",
  ~zones=Zone("4A4"),
  ~rootActor=HuntCasts.identifyActionSource,
  ~initialState,
  [
    castFrom(source)(
      "smog-first",
      One("9B5D"),
      callout("global.getBehind", ~options={durationMs: 8000.0}),
    ),
    bindAbility({
      id: "stock",
      eventKind: ActionEffect,
      match: {abilityId: Many(["9B62", "9B63"]), source},
      updateState: ({state, event}: abilityContext) => {
        ...state,
        stock: Null.make(event.abilityId == "9B62" ? "out" : "in"),
      },
    }),
    bindEffect({
      id: "forward-or-back-march",
      eventKind: GainsEffect,
      match: {effectId: Many(firstStep.keys)},
      condition: isMarchTarget,
      delayMs: Fixed(200.0),
      postRun: ({state, event}: marchContext) => {
        let first = firstStep.get(event.effectId)->Option.getOrThrow
        let second = state.side->Null.toOption->Option.getOr("unknown")
        {
          alerts: [
            authoredAlert(
              "marchSequence",
              ~options={
                severity: Info,
                durationMs: remainingWholeSecondsMs(event.durationMs, 200.0),
                values: dict{"first": first, "second": second},
              },
            ),
          ],
        }
      },
    }),
    bindEffect({
      id: "side-march",
      eventKind: GainsEffect,
      match: {effectId: Many(sideStep.keys)},
      condition: isMarchTarget,
      updateState: ({state, event}: marchContext) => {
        ...state,
        side: Null.make(sideStep.get(event.effectId)->Option.getOrThrow),
      },
      delayMs: Computed(
        ({event}: marchContext) => remainingWholeSecondsMs(event.durationMs, 4000.0),
      ),
      postRun: ({state, event}: marchContext) => {
        let side = sideStep.get(event.effectId)->Option.getOrThrow
        {
          state: state.side->Null.toOption == Some(side) ? {...state, side: Null.null} : state,
          alerts: [
            authoredAlert(
              "marchSide",
              ~options={severity: Info, durationMs: 4000.0, values: dict{"side": side}},
            ),
          ],
        }
      },
    }),
    bindAbility({
      id: "smog-with-stock",
      eventKind: StartsUsing,
      match: {abilityId: One("9B94"), source},
      delayMs: Fixed(2000.0),
      postRun: ({state}: abilityContext) => {
        let stock = state.stock->Null.toOption
        {
          state: {...state, stock: Null.null},
          alerts: [
            authoredAlert(
              "smogSequence",
              ~options={durationMs: 10500.0, values: dict{"stock": stock->Option.getOr("unknown")}},
            ),
          ],
          diagnostic: ?(Option.isNone(stock) ? Some(InsufficientEvidence) : None),
        }
      },
    }),
  ],
)
