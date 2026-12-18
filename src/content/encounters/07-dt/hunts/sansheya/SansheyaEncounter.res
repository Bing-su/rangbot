open EncounterDefinition

let source = "Sansheya"
let cast = castFrom(source)
let twinScorch = {severity: Alert, durationMs: 6700.0}
let rebirth: HuntForcedMarch.context => float = HuntForcedMarch.beforeExpiry(3000.0)
let halo = (id, abilityId, key) =>
  cast(id, One(abilityId), callout(key, ~options={durationMs: 7300.0}))

let encounter = casts(
  ~id="dt-hunt-sansheya",
  ~zoneId="4A6",
  [
    cast("veil-of-heat", One("9973"), callout("global.getOut")),
    cast("halo-of-heat", One("9974"), callout("global.getIn")),
    cast("fires-domain", One("9975"), callout("avoidCleave", ~options={severity: Info})),
    cast("twinscorch-left", One("9AB1"), rightThenLeft(twinScorch)),
    cast("twinscorch-right", One("9AB2"), leftThenRight(twinScorch)),
    cast("captive-bolt", One("9980"), stack()),
    cast("culling-blade", One("997F"), aoe()),
    bindEffect({
      id: "pyre-of-rebirth",
      eventKind: GainsEffect,
      match: {effectId: One("102C"), source},
      condition: HuntForcedMarch.isYou,
      delayMs: Computed(rebirth),
      response: stopMoving(~options={durationMs: 6000.0}, ()),
    }),
    halo("twinscorched-halo-left", "9979", "haloLeft"),
    halo("twinscorched-halo-right", "997B", "haloRight"),
    halo("twinscorched-veil-left", "997A", "veilLeft"),
    halo("twinscorched-veil-right", "997C", "veilRight"),
  ],
)
