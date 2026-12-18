open EncounterDefinition

type actor = {matches: string => bool}
type player = {isRole: string => bool}
type partyMember = {id: string, inParty: bool}
type rosterEvent = {party: array<partyMember>}
type roster = {sequence: float, event: rosterEvent}
type membership = {sequence: float, partyCount: int, members: array<string>}
type world = {
  actor: string => actor,
  player: player,
  partyRoster: unit => option<roster>,
  partyMembership: unit => option<membership>,
}
type event = {targetId: string}
type context = {event: event, world: world}

@module("#src/content/Responses.res.js") external isYou: context => bool = "isYou"

let shouldWarnDrumbeat = (context: context) => {
  if isYou(context) {
    true
  } else if !context.world.player.isRole("healer") {
    false
  } else {
    let {event, world} = context
    let target = world.actor(event.targetId)
    let roster = world.partyRoster()
    let membership = world.partyMembership()
    switch roster {
    | Some(roster)
      if membership->Option.mapOr(true, current => roster.sequence >= current.sequence) =>
      roster.event.party->Array.some(member => member.inParty && target.matches(member.id))
    | _ =>
      membership->Option.mapOr(false, current =>
        current.members->Array.length == current.partyCount &&
          current.members->Array.some(target.matches)
      )
    }
  }
}

let source = "Daivadipa"
let cast = HuntCasts.from(source)
let ids = HuntForcedMarch.effectIds

let divineCall = (effectId, message) =>
  bindEffect({
    id: "divine-call-" ++ effectId,
    eventKind: GainsEffect,
    match: {effectId: One(effectId), source},
    condition: HuntForcedMarch.isYou,
    postRun: (context: HuntForcedMarch.context) => {
      let durationMs = context.event.durationMs
      if durationMs == 0.0 {
        {}
      } else {
        {alerts: [authoredAlert(message, ~options={severity: Info, durationMs})]}
      }
    },
  })

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-daivadipa",
  ~zones=Zone("3BD"),
  ~rootActor=HuntCasts.identifyCastOrEffectSource,
  [
    onCast(
      "drumbeat",
      {abilityId: One("678E"), source},
      tankBuster({}),
      ~options={condition: shouldWarnDrumbeat},
    ),
    cast("cosmic-weave", One("6791"), callout("global.getOut")),
    cast("infernal-redemption", One("6795"), aoe()),
    cast("leftward-trisula", One("678C"), goRight()),
    cast("rightward-parasu", One("678D"), goLeft()),
    cast(
      "loyal-flame-red",
      One("6782"),
      callout("blueThenRed", ~options={speechKey: "blueThenRedSpeech"}),
    ),
    cast(
      "loyal-flame-blue",
      One("6783"),
      callout("redThenBlue", ~options={speechKey: "redThenBlueSpeech"}),
    ),
    cast("karmic-flames", One("6793"), callout("global.getOut")),
    cast("errant-akasa", One("6792"), callout("global.awayFromFront")),
    // Daivadipa warns immediately and keeps the guidance visible for the effect's duration.
    divineCall(ids.forward, "forwardMarch"),
    divineCall(ids.backward, "backwardMarch"),
    divineCall(ids.left, "leftMarch"),
    divineCall(ids.right, "rightMarch"),
  ],
)
