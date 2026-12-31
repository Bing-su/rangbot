module Alert = Callouts
type world = WorldState.queries
type target = {sourceId?: string, targetId: string, target: string}
type targetId = {targetId: string}
type source = {source: string}
type origin = {source: string, sourceId: string}
type context<'event> = {event: 'event, world: world}
type output = {alerts?: array<Alert.alert>}
type shared
@unboxed
type rec warning<'event, 'actors> =
  | Message(Alert.alert)
  | Choose(context<'event> => warning<'event, 'actors>)
  | Silent
type response<'event> = warning<'event, shared>
let rec evaluate = (response: warning<'event, 'actors>, context: context<'event>): output =>
  switch response {
  | Message(alert) => {alerts: [alert]}
  | Choose(select) => evaluate(select(context), context)
  | Silent => {}
  }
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

let plain = key => Alert.build(key, None)
// Even a constant shared response can carry an owned ID or an absolute expiry.
// Keep it on the decision path, where those fields are valid.
let constant = (key, severity, options) => Choose(
  _ => Message(Alert.buildWith(key, {severity: severity}, options)),
)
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

let isYou: selfCheck = ({event, world}) => world.player.matches(event.targetId)

let targetRelation = (world: world, targetId) =>
  if world.player.matches(targetId) {
    Self
  } else if Option.isNone(world.player.id) || Option.isNone(world.actor(Some(targetId)).id) {
    Unknown
  } else {
    Other
  }

let classifyTarget: classifier = context => {
  let {event, world} = context
  let name =
    event.target == "" || world.actor(event.sourceId).matches(event.targetId)
      ? None
      : Some(event.target)
  let relation = targetRelation(world, event.targetId)
  {relation, name}
}

let targeted = (kind, player: ActorView.t, target, options) => {
  let messages = kind == Stack ? stackMessages : tankMessages
  switch target {
  | {name: None} =>
    let severity = kind == Stack || player.isSupport ? RuleTask.Alert : RuleTask.Info
    Alert.buildWith(messages.generic, {severity: severity}, options)
  | {relation: Self} => Alert.build(messages.self, options)
  | {name: Some(name)} =>
    // Keep the full observed name for directions involving another player.
    let severity = kind == Stack ? RuleTask.Alert : RuleTask.Info
    Alert.buildWith(messages.other, {severity, values: Alert.values("player", name)}, options)
  }
}
let targetedResponse = (kind, options): response<target> => Choose(
  context => Message(targeted(kind, context.world.player, classifyTarget(context), options)),
)

let tankBusterSwap = options => {
  let swapWithoutTarget =
    options->Option.flatMap(options => options.swapWithoutTarget)->Option.getOr(false)
  Choose(
    context => {
      let {event, world} = context
      let target = classifyTarget(context)
      let otherRecipient =
        target.relation == Other && !world.actor(event.sourceId).matches(event.targetId)
      if world.player.isTank && (otherRecipient || (swapWithoutTarget && target.relation != Self)) {
        Message(Alert.build("global.tankSwap", Some({severity: RuleTask.Alarm})))
      } else if !swapWithoutTarget && Option.isNone(world.actor(Some(event.targetId)).id) {
        Message(plain(tankMessages.generic))
      } else {
        Message(targeted(TankBuster, world.player, target, Some({severity: RuleTask.Alert})))
      }
    },
  )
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
let sharedTankBuster = options => Choose(context => Message(sharedBuster(context, options)))

let awayFrom = fallback => Choose(
  context => {
    let target = classifyTarget(context)
    switch target {
    | {relation: Self} => Message(plain("global.awayFromGroup"))
    | {relation: Other, name: Some(name)} =>
      Message(Alert.named("global.awayFromPlayer", "player", name))
    | _ => Message(fallback)
    }
  },
)

let tankOrBlueMage = (player: ActorView.t) => player.isTank || player.isJob("BLU", None)

let untargetedTankCleave = player => tankOrBlueMage(player) ? "tankCleave" : "avoidTankCleave"
let tankCleave = options => Choose(
  ({event, world}: context<targetId>) => {
    let key = world.player.matches(event.targetId)
      ? "global.tankCleaveOnYou"
      : "global." ++ untargetedTankCleave(world.player)
    Message(Alert.buildWith(key, {severity: RuleTask.Info}, options))
  },
)

@val @scope("Object") external withResolver: (Alert.alert, resolver) => cueAlert = "assign"
let tankCleaveCue: cleaveCue = () => {
  let messageKey = "global.tankCleaveCue"
  let resolve = (world: world): cue => {
    messageKey,
    values: Dict.fromArray([("cue", untargetedTankCleave(world.player))]),
  }
  withResolver(Alert.build(messageKey, Some({severity: RuleTask.Info})), {resolve: resolve})
}

let controlResponse = mode => Choose(
  ({event, world}: context<source>) =>
    if mode != Stun && world.player.canInterrupt {
      Message(Alert.named("global.interruptTarget", "target", event.source))
    } else if mode != Interrupt && world.player.canStun {
      Message(Alert.named("global.stunTarget", "target", event.source))
    } else {
      Silent
    },
)

let interruptOrOut = () => Choose(
  ({event, world}: context<source>) => Message(
    world.player.canInterrupt
      ? Alert.named("global.interruptOrOut", "target", event.source)
      : plain("global.getOut"),
  ),
)

let knockbackOn = () => Choose(
  context => {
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
    Message(alert)
  },
)
let lookAwayFromSource = () => Choose(
  ({event, world}: context<origin>) =>
    world.player.matches(event.sourceId)
      ? Silent
      : Message(Alert.named("global.lookAwayFrom", "target", event.source)),
)
let lineOfSightAlert = source => Alert.named("global.breakLineOfSight", "target", source)
let breakLineOfSight = () => Choose(
  ({event}: context<source>) => Message(lineOfSightAlert(event.source)),
)

let responses: library = {
  aoe: options => constant("global.aoe", RuleTask.Info, options),
  bigAoe: options => constant("global.bigAoe", RuleTask.Info, options),
  spread: options => constant("global.spread", RuleTask.Info, options),
  moveAway: options => constant("global.moveAway", RuleTask.Info, options),
  goLeft: options => constant("global.goLeft", RuleTask.Alert, options),
  goRight: options => constant("global.goRight", RuleTask.Alert, options),
  getBehind: options => constant("global.getBehind", RuleTask.Alert, options),
  stopEverything: options => constant("global.stopEverything", RuleTask.Alarm, options),
  stopMoving: options => constant("global.stopMoving", RuleTask.Alarm, options),
  knockback: options => constant("global.knockback", RuleTask.Alert, options),
  leftThenRight: options => constant("global.leftThenRight", RuleTask.Alert, options),
  rightThenLeft: options => constant("global.rightThenLeft", RuleTask.Alert, options),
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
