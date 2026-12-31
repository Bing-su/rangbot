open EncounterDefinition

type cast = {abilityId: string}
type context = {event: cast}

let dreamer = castFrom("Invoked Dreamer")
let sawtooth = castFrom("Invoked Sawtooth")
let warg = "Traverse Warg"
let dahak = castFrom("Invoked Dahak")
let archaeodemon = castFrom("Invoked Archaeodemon")
let gusion = castFrom("Invoked Gusion")
let acheron = castFrom("Invoked Acheron")
let destrudo = castFrom("Invoked Destrudo")

let blows = matchAbility([("AD33", 3.0), ("AD34", 4.0)])

let encounter = casts(
  ~id="dt-deep-dungeon-pilgrims-traverse-91-100",
  ~zoneId="50A",
  [
    dreamer("dark-vision", One("AD3D"), getBehind()),
    dreamer("endless-nightmare", One("AD3E"), callout("global.getOut")),
    onCast("rotten-stench", {abilityId: One("ADD4"), source: "Traverse Ya-te-veo"}, getBehind()),
    onCast(
      "creeping-ivy",
      {abilityId: One("ADD3"), source: "Traverse Violet Triffid"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "whinge",
      {abilityId: One("ADE0"), source: "Invoked Poppet"},
      callout("global.outOfMelee", ~options=info),
    ),
    sawtooth("honeyed-front", One("AD44"), getBehind()),
    sawtooth("honeyed-left", One("AD45"), callout("frontRight")),
    sawtooth("honeyed-right", One("AD46"), callout("frontLeft")),
    onCast(
      "arachne-web",
      {abilityId: One("AD41"), source: "Invoked Bachelor"},
      breakLineOfSight(),
      ~condition=isTarget,
    ),
    bindAbility({
      id: "triple-quadruple-skull-dasher",
      eventKind: StartsUsing,
      match: {abilityId: Many(blows.keys), source: warg},
      postRun: ({event}: context) => {
        let count = blows.require(event.abilityId)
        let alert =
          authoredAlert("blowsThenOutOfMelee", ~options=info)->withValues(
            dict{"count": Numeric(count)},
          )
        {alerts: [alert]}
      },
    }),
    onCast("heavy-smash", {abilityId: One("AD36"), source: warg}, getBehind()),
    dahak("tail-drive", One("ADDB"), callout("global.goFront")),
    dahak("lithic-breath", One("ADDC"), callout("global.sides")),
    archaeodemon("unholy-darkness", One("ADE2"), callout("global.avoidAoe")),
    archaeodemon("karma", One("ADE3"), getBehind()),
    onCast("smashing-blow", {abilityId: One("ADE1"), source: "Traverse Malevolence"}, getBehind()),
    gusion("right-smite", One("AD39"), leftThenRight()),
    gusion("left-smite", One("AD3B"), rightThenLeft()),
    acheron("authoritys-edge-right", One("ADDD"), goLeft()),
    acheron("authoritys-edge-left", One("ADDE"), goRight()),
    destrudo("stare", One("AD42"), getBehind()),
    destrudo("mortal-gaze", One("AD43"), lookAwayFromSource()),
  ],
)
