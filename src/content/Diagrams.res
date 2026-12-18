open Instruction

type cell = {row: int, column: int, north: north}
type presets = {
  arena: (north, array<element>) => scene,
  screen: array<element> => scene,
  grid3x3: cell => scene,
}
let cellSchema: ZodSchema.t<cell> = {
  open ZodSchema
  let index = integer()->minInt(0)->maxInt(2)
  strict({"row": index, "column": index, "north": instructionNorthSchema})
}

// The preset preserves the original grid spacing and inset outline.
let size = baseSize
let gridStart = 20.0
let stride = 24.0
let arrow = north =>
  switch north {
  | Top => [(56.0, 14.0), (60.0, 19.0), (52.0, 19.0)]
  | Right => [(98.0, 56.0), (93.0, 60.0), (93.0, 52.0)]
  | Bottom => [(56.0, 98.0), (52.0, 93.0), (60.0, 93.0)]
  | Left => [(14.0, 56.0), (19.0, 52.0), (19.0, 60.0)]
  }

let square = (x, y, side, color): element => Rect({
  color,
  x: x /. size,
  y: y /. size,
  width: side /. size,
  height: side /. size,
})
let arena = (north, elements) => {reference: Arena({north: north}), elements}
let screen = elements => {reference: Screen({}), elements}

let grid3x3 = (cell: cell) => {
  let cell = ZodSchema.parse(cellSchema, cell)
  let elements = []
  for row in 0 to 2 {
    for column in 0 to 2 {
      let x = gridStart +. Int.toFloat(column) *. stride
      let y = gridStart +. Int.toFloat(row) *. stride
      let selected = row == cell.row && column == cell.column
      elements->Array.push(square(x, y, 22.0, selected ? "#86d4bb" : "#25373e"))
      if selected {
        elements->Array.push(square(x +. 1.0, y +. 1.0, 20.0, "#f8fafc"))
        elements->Array.push(square(x +. 3.0, y +. 3.0, 16.0, "#86d4bb"))
      }
    }
  }
  let points = arrow(cell.north)->Array.map(((x, y)): point => {x: x /. size, y: y /. size})
  elements->Array.push(Polygon({color: "#f8fafc", points}))
  arena(cell.north, elements)
}

let diagram: presets = {arena, screen, grid3x3}
