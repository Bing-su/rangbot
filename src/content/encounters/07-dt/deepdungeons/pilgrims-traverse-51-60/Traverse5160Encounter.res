open EncounterDefinition

type cast = {abilityId: string, castTimeMs: float, target: string, source: string}
type context = {event: cast}

let source = "Ancestral Maliktender"
let cast = castFrom(source)
let bird = castFrom("Traverse Phorusrhacos")
let saichania = castFrom("Traverse Saichania")
let howler = castFrom("Traverse Howler")

let pairedWarning = (id, firstId, firstKey, secondId, secondKey, options) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: Many([firstId, secondId]), source},
    postRun: ({event}: context) => {
      let key = event.abilityId == firstId ? firstKey : secondKey
      {alerts: [authoredAlert(key, ~options)]}
    },
  })

let encounter = casts(
  ~id="dt-deep-dungeon-pilgrims-traverse-51-60",
  ~zoneId="506",
  [
    bird("painful-gust", One("AEB7"), callout("global.getOut")),
    bird("pain-storm", One("AEB8"), getBehind()),
    bird("whorl-of-hurt", One("AEB9"), callout("global.getIn")),
    bindAbility({
      id: "smoldering-scales",
      eventKind: StartsUsing,
      match: {abilityId: One("A4E4"), source: "Traverse Monitor"},
      delayMs: Computed(({event}: context) => ReactionTiming.remaining(event.castTimeMs, 1000.0)),
      postRun: ({event}: context) => {
        let target = event.target == "" ? event.source : event.target
        {
          alerts: [
            authoredAlert(
              "stopAttackingTarget",
              ~options={values: dict{"target": target}, durationMs: 7000.0, countdownMs: 7000.0},
            ),
          ],
        }
      },
    }),
    onCast("earthen-auger", {abilityId: One("A46B"), source: "Traverse Sand Serpent"}, getBehind()),
    onCast(
      "heavy-scrapline",
      {abilityId: One("AEC1"), source: "Traverse Gigant"},
      callout("global.getOut"),
    ),
    saichania("bafflement-bulb", One("A4A0"), stunOrInterrupt()),
    saichania("trounce", One("A4A3"), getBehind()),
    saichania("mighty-spin", One("A4A4"), callout("global.getOut")),
    howler("scythe-tail", One("AEBB"), callout("global.getOut")),
    howler("master-of-levin", One("AEBC"), callout("global.getIn")),
    cast("spineshot", One("AF42"), callout("global.sides")),
    pairedWarning(
      "spinning-needles",
      "AF43",
      "rotateCounterclockwise",
      "AF44",
      "rotateClockwise",
      {durationMs: 16000.0},
    ),
    pairedWarning("stone-march", "AF3E", "marchOnce", "AF3F", "marchTwice", {severity: Info}),
  ],
)
