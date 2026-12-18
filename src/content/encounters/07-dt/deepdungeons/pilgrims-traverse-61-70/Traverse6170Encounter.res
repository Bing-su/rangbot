open EncounterDefinition

type state = {swipes: array<string>}
type ability = {abilityId: string}
type telegraph = {heading: float}
type castContext = {event: ability}
type swipeContext = {event: telegraph, state: state}

@val @scope("Math") external round: float => float = "round"

let source = "Forgiven Zeal"
let cast = castFrom(source)
let riot = castFrom("Forgiven Riot")
let grudge = castFrom("Forgiven Grudge")
let attachment = castFrom("Forgiven Attachment")
let queen = "Traverse Queen"
let voracity = castFrom("Forgiven Voracity")
let glower = Many(["A993", "A98E"])
let eye = Many(["A99A", "A99F"])
let info = {severity: Info}
let initialState = () => {swipes: []}
let swipeDirections = ["front", "right", "back", "left"]

let swipeAdvice = swipes => {
  let options = {durationMs: 18000.0}
  switch swipes {
  | [first, _, _, fourth, fifth, _, _, eighth] =>
    if first == eighth {
      authoredAlert(
        "swipeRewind",
        ~options={...options, values: dict{"first": first, "fourth": fourth}},
      )
    } else {
      authoredAlert(
        "swipeRepeat",
        ~options={
          ...options,
          values: dict{"first": first, "fourth": fourth, "fifth": fifth, "eighth": eighth},
        },
      )
    }
  | _ => authoredAlert("avoidSwipes", ~options)
  }
}

let collectSwipe = ({event, state}: swipeContext): decision<state> => {
  let heading = CompassGeometry.headingBearingRadians(event.heading)
  // The encounter aligns the telegraphs to the four cardinal axes.
  let step = round(heading /. (CompassGeometry.pi /. 2.0))
  if state.swipes->Array.length >= 8 || !Float.isFinite(step) {
    {}
  } else {
    switch swipeDirections->Array.get(mod(Float.toInt(step), 4)) {
    | None => {}
    | Some(direction) =>
      let swipes = state.swipes->Array.concat([direction])
      {state: {swipes: swipes}, alerts: swipes->Array.length == 8 ? [swipeAdvice(swipes)] : []}
    }
  }
}

let followup = (id, abilityId, firstId, firstKey, secondKey, durationMs) =>
  bindAbility({
    id,
    eventKind: ActionEffect,
    match: {abilityId, source},
    postRun: ({event}: castContext) => {
      let key = event.abilityId == firstId ? firstKey : secondKey
      {alerts: [authoredAlert(key, ~options={severity: Info, durationMs})]}
    },
  })

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-61-70",
  ~zoneId="507",
  ~initialState,
  [
    onCast(
      "body-press",
      {abilityId: One("AECC"), source: "Forgiven Doubt"},
      callout("global.outOfMelee", ~options=info),
    ),
    onCast(
      "head-butt",
      {abilityId: One("AEC4"), source: "Traverse Cliffmole"},
      callout("global.awayFromFront"),
    ),
    riot("right-sided-shockwave", One("A4E6"), leftThenRight({})),
    riot("left-sided-shockwave", One("A4E8"), rightThenLeft({})),
    onCast(
      "plain-pound",
      {abilityId: One("AED1"), source: "Traverse Gnome"},
      callout("global.outOfMelee", ~options=info),
    ),
    grudge("crystalline-stingers", One("A610"), stun()),
    grudge("hailfire", One("A613"), getBehind()),
    onCast(
      "accelerate",
      {abilityId: One("A614"), source: "Traverse Talos"},
      callout("jumpThenUnderOrOut"),
    ),
    attachment("sewer-water-front", One("AECE"), getBehind()),
    attachment("sewer-water-back", One("AECF"), callout("global.goFront")),
    onCast(
      "several-thousand-needles",
      {abilityId: One("A4EC"), source: "Forgiven Contention"},
      getBehind(),
    ),
    onCast(
      "rockslide",
      {abilityId: One("AEC7"), source: "Forgiven Imparity"},
      callout("global.intercards"),
    ),
    onCast(
      "unfinal-sting",
      {abilityId: One("A60E"), source: queen},
      callout("global.awayFromFront"),
    ),
    bindAbility({
      id: "final-sting",
      eventKind: StartsUsing,
      match: {abilityId: One("A60F"), source: queen},
      postRun: TraverseFloor.targetedNotice("finalSting", Alert, _),
    }),
    onCast("landslip", {abilityId: One("AED3"), source: "Traverse Ngozi"}, getBehind()),
    voracity("stone-gaze", One("AECA"), callout("global.awayFromFront")),
    voracity("body-slam", One("AECB"), callout("global.outOfMelee", ~options=info)),
    cast("zealous-glower", glower, callout("global.sides")),
    followup("glower-direction", glower, "A993", "dodgeBackToFront", "dodgeFrontToBack", 15000.0),
    cast("ardorous-eye", eye, callout("global.getIn")),
    followup("eye-direction", eye, "A99A", "dodgeClockwise", "dodgeCounterclockwise", 20000.0),
    cast("disorienting-groan", One("A9A7"), knockback()),
    cast("2000-mina-swing", One("A9A5"), callout("global.getOut")),
    bindAbility({
      id: "octuple-swipe-cleanup",
      eventKind: ActionEffect,
      match: {abilityId: One("A9A9"), source},
      updateState: _ => initialState(),
    }),
    bindCastExtra({
      id: "octuple-swipe",
      eventKind: StartsUsingExtra,
      match: {id: One("A9AD")},
      postRun: collectSwipe,
    }),
  ],
)
