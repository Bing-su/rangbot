%%raw(`import "#src/ui/styles.css";`)

open Instruction
module Browser = BrowserFixture

external preview: scene => DiagnosticPreview.instruction = "%identity"

let query = Browser.query()
let north = Browser.get(query, "orientation") == Some("right") ? Right : Top
let row = north == Right ? 2 : 0
let validate = scene => ZodSchema.parse(instructionSchema, scene)
let sceneDescription = "Center circle; triangle left, image right"
let grid = (Diagrams.grid3x3({column: 2, north, row}), "Move to the northeast cell")
let scene = if Browser.has(query, "scene") {
  let demo = SceneFixture.scene
  let value = north == Right ? {...demo, reference: Arena({north: north})} : demo
  (validate(value), sceneDescription)
} else {
  grid
}
let scene = Browser.has(query, "broken")
  ? (validate(SceneFixture.brokenScene), sceneDescription)
  : scene
let scene = if Browser.has(query, "semantic") {
  let visual = DynamicInstructionFixture.visualForCast({castTimeMs: 3000.0})
  (validate(visual.instruction->Option.getOrThrow), "Move left; avoid the center")
} else {
  scene
}
let scene = if Browser.has(query, "labels") {
  let labels = Diagrams.screen([
    Marker({label: "A", position: {x: 0.25, y: 0.5}, radius: 0.12, role: Safe}),
    Marker({label: "12", position: {x: 0.75, y: 0.5}, radius: 0.12, role: Danger}),
  ])
  (validate(labels), "Go to A; avoid 12")
} else {
  scene
}
let (instruction, text) = if Browser.has(query, "sector") {
  let sector = Diagrams.screen([
    Sector({
      center: {x: 0.5, y: 0.5},
      endDegrees: 45.0,
      radius: 0.4,
      role: Danger,
      startDegrees: 315.0,
    }),
    Marker({position: {x: 0.5, y: 0.8}, radius: 0.1, role: Safe}),
  ])
  (validate(sector), "Avoid the upper sector; move down")
} else {
  scene
}

Browser.mount(
  <InstructionPreview
    errorText="Instruction image failed" instruction={preview(instruction)} lang={None} text
  />,
)
