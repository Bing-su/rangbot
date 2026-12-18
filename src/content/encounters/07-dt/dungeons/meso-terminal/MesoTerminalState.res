type bombardment =
  | @as("beforeStorm") BeforeStorm | @as("afterStorm") AfterStorm | @as("done") Done
type state = {
  spheres: array<CompassGeometry.point>,
  executionerId: Null.t<string>,
  bombardment: bombardment,
  bombardmentSide: Null.t<string>,
  diagonal: Null.t<string>,
  orthogonal: Null.t<string>,
}

let initialState = () => {
  spheres: [],
  executionerId: Null.null,
  bombardment: BeforeStorm,
  bombardmentSide: Null.null,
  diagonal: Null.null,
  orthogonal: Null.null,
}
