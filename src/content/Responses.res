module Alert = Callouts
type world = WorldState.queries
type target = {sourceId?: string, targetId: string, target: string}
type targetId = {targetId: string}
type source = {source: string}
type origin = {source: string, sourceId: string}
type context<'event> = {event: 'event, world: world}
type output = {alerts?: array<Alert.alert>}
type response<'event> = {evaluate: context<'event> => output}
type relation = | @as("self") Self | @as("other") Other | @as("unknown") Unknown
type classification = {relation: relation, name: option<string>}
type classifier = context<target> => classification
type selfCheck = context<target> => bool

type names = {generic: string, self: string, other: string}
type kind = TankBuster | Stack
type swapOptions = {swapWithoutTarget?: bool}
type controlMode = Interrupt | Stun | Either
type cue = {messageKey: string, values: dict<string>}
type cueAlert = {resolve: world => cue}
type cleaveCue = unit => cueAlert
type library = {
  aoe: option<Alert.options> => response<unknown>,
  bigAoe: option<Alert.options> => response<unknown>,
  spread: option<Alert.options> => response<unknown>,
  moveAway: option<Alert.options> => response<unknown>,
  goLeft: option<Alert.options> => response<unknown>,
  goRight: option<Alert.options> => response<unknown>,
  getBehind: option<Alert.options> => response<unknown>,
  stopEverything: option<Alert.options> => response<unknown>,
  stopMoving: option<Alert.options> => response<unknown>,
  knockback: option<Alert.options> => response<unknown>,
  leftThenRight: option<Alert.options> => response<unknown>,
  rightThenLeft: option<Alert.options> => response<unknown>,
  stack: option<Alert.options> => response<target>,
  awayFrom: Alert.alert => response<target>,
  tankBuster: option<Alert.options> => response<target>,
  tankBusterSwap: option<swapOptions> => response<target>,
  sharedTankBuster: option<Alert.options> => response<target>,
  tankCleave: option<Alert.options> => response<targetId>,
  stun: unit => response<source>,
  interrupt: unit => response<source>,
  interruptOrOut: unit => response<source>,
  stunOrInterrupt: unit => response<source>,
  knockbackOn: unit => response<target>,
  lookAwayFromSource: unit => response<origin>,
  breakLineOfSight: unit => response<source>,
}

let single = (alert: Alert.alert): output => {alerts: [alert]}
let plain = key => Alert.build(key, None)
let static = (key, severity, options) => {
  evaluate: _ => single(Alert.build(key, Some(Alert.merge({Alert.severity: severity}, options)))),
}
let tankMessages = {
  generic: "global.tankBuster",
  self: "global.tankBusterOnYou",
  other: "global.tankBusterOnPlayer",
}
let stackMessages = {
  generic: "global.stackMarker",
  self: "global.stackOnYou",
  other: "global.stackOnPlayer",
}

let isYou: selfCheck = ({event, world}) => world.player.matches(Some(event.targetId))

let classifyTarget: classifier = context => {
  let {event, world} = context
  let name =
    event.target == "" || world.actor(event.sourceId).matches(Some(event.targetId))
      ? None
      : Some(event.target)
  let relation = if isYou(context) {
    Self
  } else if Option.isNone(world.player.id) || Option.isNone(world.actor(Some(event.targetId)).id) {
    Unknown
  } else {
    Other
  }
  {relation, name}
}

let targeted = (kind, player: ActorView.t, target) => {
  let messages = kind == Stack ? stackMessages : tankMessages
  switch target {
  | {name: None} =>
    let role = player.role(None)
    let severity =
      kind == Stack || role == Some("tank") || role == Some("healer") ? "alert" : "info"
    Alert.build(messages.generic, Some({severity: severity}))
  | {relation: Self} => plain(messages.self)
  | {name: Some(name)} =>
    // Keep the full observed name for directions involving another player.
    let severity = kind == Stack ? "alert" : "info"
    Alert.build(messages.other, Some({severity, values: Alert.values("player", name)}))
  }
}
let targetedResponse = (kind, options): response<target> => {
  evaluate: context =>
    single(Alert.merge(targeted(kind, context.world.player, classifyTarget(context)), options)),
}

let tankBusterSwap = options => {
  let swapWithoutTarget =
    options->Option.flatMap(options => options.swapWithoutTarget)->Option.getOr(false)
  {
    evaluate: context => {
      let {event, world} = context
      let target = classifyTarget(context)
      let otherRecipient =
        target.relation == Other && !world.actor(event.sourceId).matches(Some(event.targetId))
      if (
        world.player.isRole("tank", None) &&
        (otherRecipient || (swapWithoutTarget && target.relation != Self))
      ) {
        single(Alert.build("global.tankSwap", Some({severity: "alarm"})))
      } else if !swapWithoutTarget && Option.isNone(world.actor(Some(event.targetId)).id) {
        single(plain(tankMessages.generic))
      } else {
        single({...targeted(TankBuster, world.player, target), severity: "alert"})
      }
    },
  }
}

let sharedBuster = (context: context<target>) => {
  let {event, world} = context
  let target = classifyTarget(context)
  switch (target.relation, world.player.role(None)) {
  | (Self, _) => plain("global.sharedTankBusterOnYou")
  | (_, Some("dps")) => Alert.build("global.avoidTankCleave", Some({severity: "info"}))
  | (_, role) =>
    let severity = Option.isNone(role) ? "info" : "alert"
    switch target.name {
    | Some(name) if Option.isSome(world.actor(Some(event.targetId)).id) =>
      Alert.build(
        "global.sharedTankBusterOnPlayer",
        Some({severity, values: Alert.values("player", name)}),
      )
    | _ => Alert.build("global.sharedTankBuster", Some({severity: severity}))
    }
  }
}
let sharedTankBuster = options => {
  evaluate: context => single(Alert.merge(sharedBuster(context), options)),
}

let awayFrom = fallback => {
  evaluate: context => {
    let target = classifyTarget(context)
    switch target {
    | {relation: Self} => single(plain("global.awayFromGroup"))
    | {relation: Other, name: Some(name)} =>
      single(Alert.named("global.awayFromPlayer", "player", name))
    | _ => single(fallback)
    }
  },
}

let tankOrBlueMage = (player: ActorView.t) =>
  player.isRole("tank", None) || player.isJob("BLU", None)

let untargetedTankCleave = player => tankOrBlueMage(player) ? "tankCleave" : "avoidTankCleave"
let tankCleave = options => {
  evaluate: ({event, world}: context<targetId>) => {
    let key = world.player.matches(Some(event.targetId))
      ? "global.tankCleaveOnYou"
      : "global." ++ untargetedTankCleave(world.player)
    single(Alert.build(key, Some(Alert.merge({Alert.severity: "info"}, options))))
  },
}

let tankCleaveCue: cleaveCue = () => {
  let messageKey = "global.tankCleaveCue"
  let resolve = (world: world) => {
    messageKey,
    values: Dict.fromArray([("cue", untargetedTankCleave(world.player))]),
  }
  Alert.merge(Alert.build(messageKey, Some({severity: "info"})), {resolve: resolve})
}

let controlResponse = mode => {
  evaluate: ({event, world}: context<source>) =>
    if mode != Stun && world.player.hasCapability("silence", None) {
      single(Alert.named("global.interruptTarget", "target", event.source))
    } else if mode != Interrupt && world.player.hasCapability("stun", None) {
      single(Alert.named("global.stunTarget", "target", event.source))
    } else {
      {}
    },
}

let interruptOrOut = () => {
  evaluate: ({event, world}: context<source>) =>
    single(
      world.player.hasCapability("silence", None)
        ? Alert.named("global.interruptOrOut", "target", event.source)
        : plain("global.getOut"),
    ),
}

let knockbackOn = () => {
  evaluate: context => {
    let alert = if isYou(context) {
      Alert.build("global.knockbackOnYou", Some({severity: "info"}))
    } else if context.event.target == "" {
      Alert.build("global.knockback", Some({severity: "info"}))
    } else {
      Alert.build(
        "global.knockbackOnPlayer",
        Some({
          severity: "info",
          values: Alert.values("player", context.event.target),
        }),
      )
    }
    single(alert)
  },
}
let lookAwayFromSource = () => {
  evaluate: ({event, world}: context<origin>) =>
    world.player.matches(Some(event.sourceId))
      ? {}
      : single(Alert.named("global.lookAwayFrom", "target", event.source)),
}
let breakLineOfSight = () => {
  evaluate: ({event}: context<source>) =>
    single(Alert.named("global.breakLineOfSight", "target", event.source)),
}

let responses: library = {
  aoe: options => static("global.aoe", "info", options),
  bigAoe: options => static("global.bigAoe", "info", options),
  spread: options => static("global.spread", "info", options),
  moveAway: options => static("global.moveAway", "info", options),
  goLeft: options => static("global.goLeft", "alert", options),
  goRight: options => static("global.goRight", "alert", options),
  getBehind: options => static("global.getBehind", "alert", options),
  stopEverything: options => static("global.stopEverything", "alarm", options),
  stopMoving: options => static("global.stopMoving", "alarm", options),
  knockback: options => static("global.knockback", "alert", options),
  leftThenRight: options => static("global.leftThenRight", "alert", options),
  rightThenLeft: options => static("global.rightThenLeft", "alert", options),
  stack: options => targetedResponse(Stack, options),
  awayFrom,
  tankBuster: options => targetedResponse(TankBuster, options),
  tankBusterSwap,
  sharedTankBuster,
  tankCleave,
  stun: () => controlResponse(Stun),
  interrupt: () => controlResponse(Interrupt),
  interruptOrOut,
  stunOrInterrupt: () => controlResponse(Either),
  knockbackOn,
  lookAwayFromSource,
  breakLineOfSight,
}
