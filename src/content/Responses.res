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
type resolver = {resolve: world => cue}
type cueAlert = {...Alert.alert, ...resolver}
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
  evaluate: _ => single(Alert.buildWith(key, {severity: severity}, options)),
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

let targetRelation = (world: world, targetId) =>
  if world.player.matches(Some(targetId)) {
    Self
  } else if Option.isNone(world.player.id) || Option.isNone(world.actor(Some(targetId)).id) {
    Unknown
  } else {
    Other
  }

let classifyTarget: classifier = context => {
  let {event, world} = context
  let name =
    event.target == "" || world.actor(event.sourceId).matches(Some(event.targetId))
      ? None
      : Some(event.target)
  let relation = targetRelation(world, event.targetId)
  {relation, name}
}

let targeted = (kind, player: ActorView.t, target, options) => {
  let messages = kind == Stack ? stackMessages : tankMessages
  switch target {
  | {name: None} =>
    let role = player.role(None)
    let severity =
      kind == Stack || role == Some("tank") || role == Some("healer")
        ? RuleTask.Alert
        : RuleTask.Info
    Alert.buildWith(messages.generic, {severity: severity}, options)
  | {relation: Self} => Alert.build(messages.self, options)
  | {name: Some(name)} =>
    // Keep the full observed name for directions involving another player.
    let severity = kind == Stack ? RuleTask.Alert : RuleTask.Info
    Alert.buildWith(messages.other, {severity, values: Alert.values("player", name)}, options)
  }
}
let targetedResponse = (kind, options): response<target> => {
  evaluate: context =>
    single(targeted(kind, context.world.player, classifyTarget(context), options)),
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
        single(Alert.build("global.tankSwap", Some({severity: RuleTask.Alarm})))
      } else if !swapWithoutTarget && Option.isNone(world.actor(Some(event.targetId)).id) {
        single(plain(tankMessages.generic))
      } else {
        single(targeted(TankBuster, world.player, target, Some({severity: RuleTask.Alert})))
      }
    },
  }
}

let sharedBuster = (context: context<target>, options) => {
  let {event, world} = context
  let target = classifyTarget(context)
  switch (target.relation, world.player.role(None)) {
  | (Self, _) => Alert.build("global.sharedTankBusterOnYou", options)
  | (_, Some("dps")) =>
    Alert.buildWith("global.avoidTankCleave", {severity: RuleTask.Info}, options)
  | (_, role) =>
    let severity = Option.isNone(role) ? RuleTask.Info : RuleTask.Alert
    switch target.name {
    | Some(name) if Option.isSome(world.actor(Some(event.targetId)).id) =>
      Alert.buildWith(
        "global.sharedTankBusterOnPlayer",
        {severity, values: Alert.values("player", name)},
        options,
      )
    | _ => Alert.buildWith("global.sharedTankBuster", {severity: severity}, options)
    }
  }
}
let sharedTankBuster = options => {
  evaluate: context => single(sharedBuster(context, options)),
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
    single(Alert.buildWith(key, {severity: RuleTask.Info}, options))
  },
}

@val @scope("Object") external withResolver: (Alert.alert, resolver) => cueAlert = "assign"
let tankCleaveCue: cleaveCue = () => {
  let messageKey = "global.tankCleaveCue"
  let resolve = (world: world): cue => {
    messageKey,
    values: Dict.fromArray([("cue", untargetedTankCleave(world.player))]),
  }
  withResolver(Alert.build(messageKey, Some({severity: RuleTask.Info})), {resolve: resolve})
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
      Alert.build("global.knockbackOnYou", Some({severity: RuleTask.Info}))
    } else if context.event.target == "" {
      Alert.build("global.knockback", Some({severity: RuleTask.Info}))
    } else {
      Alert.build(
        "global.knockbackOnPlayer",
        Some({
          severity: RuleTask.Info,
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
let lineOfSightAlert = source => Alert.named("global.breakLineOfSight", "target", source)
let breakLineOfSight = () => {
  evaluate: ({event}: context<source>) => single(lineOfSightAlert(event.source)),
}

let responses: library = {
  aoe: options => static("global.aoe", RuleTask.Info, options),
  bigAoe: options => static("global.bigAoe", RuleTask.Info, options),
  spread: options => static("global.spread", RuleTask.Info, options),
  moveAway: options => static("global.moveAway", RuleTask.Info, options),
  goLeft: options => static("global.goLeft", RuleTask.Alert, options),
  goRight: options => static("global.goRight", RuleTask.Alert, options),
  getBehind: options => static("global.getBehind", RuleTask.Alert, options),
  stopEverything: options => static("global.stopEverything", RuleTask.Alarm, options),
  stopMoving: options => static("global.stopMoving", RuleTask.Alarm, options),
  knockback: options => static("global.knockback", RuleTask.Alert, options),
  leftThenRight: options => static("global.leftThenRight", RuleTask.Alert, options),
  rightThenLeft: options => static("global.rightThenLeft", RuleTask.Alert, options),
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
