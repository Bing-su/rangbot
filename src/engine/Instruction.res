type point = CompassGeometry.point

type role = | @as("danger") Danger | @as("neutral") Neutral | @as("safe") Safe
type north = | @as("bottom") Bottom | @as("left") Left | @as("right") Right | @as("top") Top
@tag("kind")
type reference = | @as("arena") Arena({north: north}) | @as("screen") Screen({})

@tag("kind")
type element =
  | @as("rect") Rect({color: string, x: float, y: float, width: float, height: float})
  | @as("circle") Circle({color: string, x: float, y: float, radius: float})
  | @as("line") Line({color: string, from: point, to: point, width: float})
  | @as("polygon") Polygon({color: string, points: array<point>})
  | @as("sector")
  Sector({
      role: role,
      center: point,
      radius: float,
      startDegrees: float,
      endDegrees: float,
    })
  | @as("marker") Marker({role: role, position: point, radius: float, label?: string})
  | @as("path") Path({role: role, points: array<point>, width: float})
  | @as("image") Image({src: string, x: float, y: float, width: float, height: float})

type scene = {elements: array<element>, reference: reference}

let baseSize = 112.0

module Schema = {
  open ZodSchema
  @send external below: (t<float>, float) => t<float> = "lt"
  let coordinate = finiteNumber()->minFloat(0.0)->maxFloat(1.0)
  let positive = finiteNumber()->positive->maxFloat(1.0)
  let color = text()->matchText(/^#[\da-f]{6}(?:[\da-f]{2})?$/i)
  let point: t<point> = strict({"x": coordinate, "y": coordinate})
  let north = enumeration([Top, Right, Bottom, Left])
  let screen: t<reference> = strict({"kind": literal("screen")})
  let arena: t<reference> = strict({"kind": literal("arena"), "north": north})
  let reference = discriminated("kind", [screen, arena])
  let role = enumeration([Safe, Danger, Neutral])
  let angle = finiteNumber()->minFloat(0.0)->below(360.0)
  let rect: t<element> = strict({
    "color": color,
    "height": positive,
    "kind": literal("rect"),
    "width": positive,
    "x": coordinate,
    "y": coordinate,
  })
  let circle: t<element> = strict({
    "color": color,
    "kind": literal("circle"),
    "radius": positive,
    "x": coordinate,
    "y": coordinate,
  })
  let line: t<element> = strict({
    "color": color,
    "from": point,
    "kind": literal("line"),
    "to": point,
    "width": positive,
  })
  let polygon: t<element> = strict({
    "color": color,
    "kind": literal("polygon"),
    "points": point->array->minItems(3)->maxItems(32),
  })
  type sector = {startDegrees: float, endDegrees: float}
  let sector: t<sector> = strict({
    "center": point,
    "endDegrees": angle,
    "kind": literal("sector"),
    "radius": positive,
    "role": role,
    "startDegrees": angle,
  })->refineMessage(
    sector => sector.startDegrees != sector.endDegrees,
    "A sector needs a nonzero sweep",
  )
  type marker = {label?: string, radius: float}
  let marker: t<marker> = strict({
    "kind": literal("marker"),
    "label": text()->matchText(/^[A-Za-z0-9]{1,3}$/)->optional,
    "position": point,
    "radius": positive,
    "role": role,
  })->refineMessage(
    marker => Option.isNone(marker.label) || marker.radius >= 0.09,
    "A labeled marker needs enough space for its label",
  )
  type path = {points: array<point>}
  let endpointHasDirection = ({points}: path) => {
    let count = points->Array.length
    switch (points->Array.get(count - 1), points->Array.get(count - 2)) {
    | (Some(last), Some(previous)) => last.x != previous.x || last.y != previous.y
    | _ => false
    }
  }
  let path: t<path> = strict({
    "kind": literal("path"),
    "points": point->array->minItems(2)->maxItems(32),
    "role": role,
    "width": positive,
  })->refineMessage(endpointHasDirection, "A path needs a direction at its endpoint")
  let image: t<element> = strict({
    "height": positive,
    "kind": literal("image"),
    "src": text()
    ->limitText(100_000)
    ->matchText(/^data:image\/(?:png|jpeg|webp);base64,[a-z\d+/]+={0,2}$/i),
    "width": positive,
    "x": coordinate,
    "y": coordinate,
  })
  let element = discriminated(
    "kind",
    [rect, circle, line, polygon, variant(sector), variant(marker), variant(path), image],
  )
  let instruction: t<scene> = strict({
    "elements": element->array->minItems(1)->maxItems(32),
    "reference": reference,
  })
}
let instructionNorthSchema = Schema.north
let instructionSchema = Schema.instruction
