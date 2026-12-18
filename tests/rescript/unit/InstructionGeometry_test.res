open Instruction
module Check = LogTest.Check
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@module("fast-check")
external coordinates: {"x": Check.generator<float>, "y": Check.generator<float>} => Check.generator<
  point,
> = "record"
@module("fast-check")
external pathCases: (
  Check.generator<array<point>>,
  Check.generator<point>,
  Check.generator<float>,
  Check.generator<string>,
  (array<point>, point, float, string) => unit,
) => Check.property = "property"
external asCell: {"row": float, "column": float, "north": north} => Diagrams.cell = "%identity"
let equal = LogTest.equal
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let verify = (name, check) => Vitest.verify("visual instructions " ++ name, check)
let schema = instructionSchema
let scene = SceneFixture.scene
let valid = input => ZodSchema.safeParse(schema, input).data->Option.isSome
let screen = element => Diagrams.screen([element])
let wrap = (value, period) => value -. Math.floor(value /. period) *. period

verify("expands a highlighted grid cell and its north arrow into validated scene elements", () => {
  let grid = Diagrams.diagram.grid3x3({row: 2, column: 0, north: Right})
  equal(ZodSchema.parse(schema, grid), grid)
  equal(grid.reference, Arena({north: Right}))
  equal(grid.elements->Array.length, 12)
  let highlight = Rect({
    x: 21.0 /. 112.0,
    y: 69.0 /. 112.0,
    width: 20.0 /. 112.0,
    height: 20.0 /. 112.0,
    color: "#f8fafc",
  })
  equal(grid.elements->Array.some(element => element == highlight), true)
  equal(
    grid.elements->Array.at(-1),
    Some(
      Polygon({
        color: "#f8fafc",
        points: [
          {x: 98.0 /. 112.0, y: 0.5},
          {x: 93.0 /. 112.0, y: 60.0 /. 112.0},
          {x: 93.0 /. 112.0, y: 52.0 /. 112.0},
        ],
      }),
    ),
  )
})

verify("rejects invalid indices at the authoring boundary", () => {
  Vitest.expect(() => Diagrams.diagram.grid3x3({row: -1, column: 0, north: Top}))->throws(
    "Too small: expected number to be >=0",
  )
  Vitest.expect(() => Diagrams.diagram.grid3x3({row: 0, column: 3, north: Top}))->throws(
    "Too big: expected number to be <=2",
  )
  Vitest.expect(() =>
    Diagrams.diagram.grid3x3(asCell({"row": 0.5, "column": 1.0, "north": Left}))
  )->throws("Invalid input: expected int, received number")
})

verify("validates clockwise sectors, including sweeps across zero degrees", () => {
  Check.verify(
    Check.twoArguments(
      Check.integer({"min": 0.0, "max": 35999.0}),
      Check.integer({"min": 1.0, "max": 35999.0}),
      (start, sweep) => {
        // Hundredths cover the source bounds and both sides of north.
        let center: point = {x: 0.5, y: 0.5}
        let sector = (startDegrees, endDegrees) =>
          screen(Sector({center, endDegrees, radius: 0.4, role: Danger, startDegrees}))
        let before = start /. 100.0
        let after = wrap(start +. sweep, 36000.0) /. 100.0
        equal(valid(sector(before, after)), true)
        equal(valid(sector(after, after)), false)
        equal(valid(sector(before, 360.0)), false)
        equal(valid(sector(-0.01, after)), false)
      },
    ),
    {"numRuns": 100, "examples": [(31500.0, 9000.0), (0.0, 1.0), (35999.0, 1.0)]},
  )
})

verify("accepts short marker symbols and rejects unreadable or arbitrary labels", () => {
  let marker = (label, radius) =>
    screen(Marker({label, radius, position: {x: 0.5, y: 0.5}, role: Safe}))
  equal(valid(marker("A", 0.1)), true)
  equal(valid(marker("A", 0.09)), true)
  equal(valid(marker("A", 0.01)), false)
  equal(valid(marker("long text", 0.1)), false)
})

verify("builds the same scene format for screen and arena coordinates", () => {
  let {elements} = ZodSchema.parse(schema, scene)
  strict(ZodSchema.parse(schema, Diagrams.diagram.screen(elements)), scene)
  strict(
    ZodSchema.parse(schema, Diagrams.diagram.arena(Right, elements)),
    {...scene, reference: Arena({north: Right})},
  )
})

verify("rejects missing reference, out-of-bounds coordinates, and remote images", () => {
  equal(valid({"elements": scene.elements, "reference": {"kind": "arena"}}), false)
  equal(valid(screen(Circle({color: "#86d4bb", radius: 0.18, x: 2.0, y: 0.5}))), false)
  equal(valid(screen(SceneFixture.imageTile("https://example.com/image.png"))), false)
})

verify("requires a distinct final path segment even when earlier points repeat", () => {
  let coordinate = Check.integer({"min": 0.0, "max": 100.0})
  let point = coordinates({"x": coordinate, "y": coordinate})
  let anchor: point = {x: 50.0, y: 50.0}
  let path = points =>
    screen(
      Path({
        points: points->Array.map(({x, y}: point): point => {x: x /. 100.0, y: y /. 100.0}),
        role: Safe,
        width: 0.03,
      }),
    )
  Check.verify(
    pathCases(
      Check.array(point, {"maxLength": 30}),
      point,
      Check.integer({"min": 1.0, "max": 100.0}),
      Check.constants(["x", "y"]),
      (prefix, anchor, step, axis) => {
        let endpoint =
          axis == "x"
            ? {...anchor, x: wrap(anchor.x +. step, 101.0)}
            : {...anchor, y: wrap(anchor.y +. step, 101.0)}
        equal(valid(path(prefix->Array.concat([anchor, endpoint]))), true)
        equal(valid(path(prefix->Array.concat([anchor, anchor]))), false)
      },
    ),
    {"numRuns": 100, "examples": [([], anchor, 1.0, "x"), ([anchor, anchor], anchor, 1.0, "y")]},
  )
})
