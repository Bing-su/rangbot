open EncounterDefinition

type threadedTarget = {target: string}
type thread = {event: threadedTarget}

let source = "Zeromus"
let cast = castFrom(source)

let encounter = casts(
  ~id="ew-trial-zeromus",
  ~zoneId="490",
  [
    onActionEffect(
      "abyssal-nox",
      {abilityId: One("8AF7"), source},
      callout("healToFull"),
      ~suppressMs=5000.0,
    ),
    onActionEffect(
      "abyssal-echoes",
      {abilityId: One("8AF9"), source},
      callout("avoidGlowingCircles", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    bindAbility({
      id: "sable-thread",
      eventKind: ActionEffect,
      match: {abilityId: One("8AEF"), source},
      condition: ({event}: thread) => event.target != "",
      alert: authoredAlert("sableThread"),
      resolve: ({event}: thread) => dict{"player": event.target},
    }),
    onCast(
      "visceral-whirl-ne",
      {abilityId: One("8AFB")},
      callout("whirlingNE", ~options={severity: Info, speechKey: "whirlingNESpeech"}),
    ),
    cast(
      "visceral-whirl-nw",
      One("8AFE"),
      callout("whirlingNW", ~options={severity: Info, speechKey: "whirlingNWSpeech"}),
    ),
    onHeadMarker("dark-matter", One("016C"), tankBuster()),
    onHeadMarker("spread-markers", Many(["00C5", "0178"]), spread(), ~condition=isTarget),
    cast("fractured-eventide-ne", One("8AF3"), callout("northeast")),
    cast("fractured-eventide-nw", One("8AF4"), callout("northwest")),
    cast("flare", One("8B12"), callout("tower")),
    onActionEffect(
      "flare-hit",
      {abilityId: One("8B12"), source},
      callout("global.getOut", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    cast("big-bang-and-crunch", Many(["8B03", "8B04"]), aoe()),
    onGainsEffect(
      "acceleration-bomb",
      {effectId: One("A61")},
      stopEverything(),
      ~condition=isEffectTarget,
      ~delayMs=beforeExpiry(3000.0),
    ),
    onHeadMarker("the-dark-beckons", One("0064"), stack()),
    cast("nostalgia", One("8B1A"), bigAoe()),
    onHeadMarker("akh-rhai", One("0017"), callout("akhRhai"), ~condition=isTarget),
  ],
)
