open EncounterDefinition

let cast = HuntCasts.from("Sugriva")

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-sugriva",
  ~zones=Zone("3BD"),
  [
    cast("spark", One("6A55"), callout("global.getIn")),
    cast("scythe-tail", One("6A56"), callout("global.getOut")),
    cast("twister", One("6A53"), callout("knockbackStack", ~options={severity: Info})),
    cast("butcher", One("6A57"), tankCleave()),
    cast("rock-throw", One("6A59"), getBehind()),
    cast("crosswind", One("6A5B"), aoe()),
  ],
)
