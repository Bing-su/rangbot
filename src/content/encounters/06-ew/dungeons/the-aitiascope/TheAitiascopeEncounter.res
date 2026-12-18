open EncounterDefinition

let liviaCast = castFrom("Livia the Undeterred")
let rhitahtynCast = castFrom("Rhitahtyn the Unshakable")
let amonCast = castFrom("Amon the Undying")

let encounter = define({
  id: "ew-dungeon-the-aitiascope",
  zoneId: Zone("3D2"),
  triggers: [
    liviaCast("frustration", One("6448"), aoe()),
    liviaCast("aglaea-climb-ne-sw", One("6442"), callout("backRightFrontLeft")),
    liviaCast("aglaea-climb-nw-se", One("6443"), callout("backLeftFrontRight")),
    liviaCast("aglaea-bite", One("6449"), tankCleave(~options={severity: Alert}, ())),
    liviaCast("ignis-odi", One("644D"), stack()),
    rhitahtynCast("tartarean-impact", One("6455"), aoe()),
    rhitahtynCast(
      "shield-skewer",
      One("6450"),
      callout("brokenCrystal", ~options={severity: Info}),
    ),
    rhitahtynCast("shrapnel-shell", One("6452"), callout("crosshairs", ~options={severity: Info})),
    rhitahtynCast("anvil-of-tartarus", One("6456"), tankBuster({})),
    onCast("lost-opportunity", {abilityId: One("6B1F"), source: "Sinking Regret"}, stun()),
    amonCast("dark-forte", One("6464"), tankBuster({})),
    bindAbility({
      id: "dreams-of-ice",
      eventKind: ActionEffect,
      match: {abilityId: One("6C6C"), source: "Ysayle's Spirit"},
      alert: authoredAlert("hideBehindIce"),
      suppressMs: Fixed(1000.0),
    }),
    amonCast("entracte", One("6465"), aoe()),
    amonCast("right-firaga-forte", One("6460"), goRight()),
    amonCast("left-firaga-forte", One("6461"), goLeft()),
  ],
})
