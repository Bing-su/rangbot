type side = | @as("left") Left | @as("right") Right
type movement = Under | In | Out

let boss = EncounterDefinition.enemy("Zoraal Ja")
let sides = boss.casts([("936B", Left), ("936C", Right)])
let delayMs = 300.0

let message = (movement, side) =>
  switch (movement, side) {
  | (Under, None) => "global.getUnder"
  | (Under, Some(Left)) => "underLeft"
  | (Under, Some(Right)) => "underRight"
  | (In, None) => "global.getIn"
  | (In, Some(Left)) => "inLeft"
  | (In, Some(Right)) => "inRight"
  | (Out, None) => "global.getOut"
  | (Out, Some(Left)) => "outLeft"
  | (Out, Some(Right)) => "outRight"
  }
