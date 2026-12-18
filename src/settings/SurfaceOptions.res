open ZodSchema

type density = OverlayFrame.density = | @as("comfortable") Comfortable | @as("compact") Compact
type scale = int

type dimensions = SurfacePosition.size
type opacity = SurfaceGeometry.opacity

type presentation = {style: t<OverlayTheme.style>, timelineDensity: t<density>}
let style = enumeration(OverlayTheme.styles)
let densities = [Comfortable, Compact]
let timelineDensity = enumeration(densities)
let presentation: presentation = {style, timelineDensity}

type scaling = {defaultValue: scale, schema: t<scale>, values: array<scale>}
let values = [75, 100, 125, 150]
let overlayScale: scaling = {defaultValue: 100, schema: literals(values), values}

type limits = SurfaceGeometry.dimensionBounds
type sizePolicy = {
  schema: t<dimensions>,
  defaults: SurfacePosition.surfaces<dimensions>,
  limits: limits,
}

let pixelBounds = ({min: minimum, max: maximum}: SurfaceGeometry.bounds) =>
  finiteNumber()->integral->minFloat(minimum)->maxFloat(maximum)

// Physical dimensions share the host's pixel buffer limits.
let limits: limits = {width: {min: 240.0, max: 900.0}, height: {min: 120.0, max: 1600.0}}
let dimensions = strict({
  "width": pixelBounds(limits.width),
  "height": pixelBounds(limits.height),
})
let sizes: SurfacePosition.surfaces<dimensions> = {
  timeline: {width: 380.0, height: 440.0},
  alerts: {width: 560.0, height: 440.0},
}
let surfaceSize: sizePolicy = {schema: dimensions, defaults: sizes, limits}

type opacityPolicy = {
  percentage: t<float>,
  schema: t<opacity>,
  defaults: SurfacePosition.surfaces<opacity>,
  minimum: float,
  maximum: float,
}
let minimum = 0.0
let maximum = 100.0
let percentage = finiteNumber()->integral->minFloat(minimum)->maxFloat(maximum)
let opacity = strict({"background": percentage, "content": percentage})
let opacities: SurfacePosition.surfaces<opacity> = {
  timeline: {background: 80.0, content: 100.0},
  alerts: {background: 80.0, content: 100.0},
}
let surfaceOpacity: opacityPolicy = {
  percentage,
  schema: opacity,
  defaults: opacities,
  minimum,
  maximum,
}
