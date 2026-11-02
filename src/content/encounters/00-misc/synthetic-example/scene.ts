/* oxlint-disable id-length -- Normalized points conventionally use x/y. */
// This synthetic scene demonstrates composable shapes and a local image.
const scene = {
  elements: [
    { color: "#25373e", height: 1, kind: "rect", width: 1, x: 0, y: 0 },
    { color: "#86d4bb", kind: "circle", radius: 0.18, x: 0.5, y: 0.5 },
    {
      color: "#ffdd00",
      from: { x: 0.1, y: 0.1 },
      kind: "line",
      to: { x: 0.9, y: 0.1 },
      width: 0.04,
    },
    {
      color: "#ff0000",
      kind: "polygon",
      points: [
        { x: 0.1, y: 0.7 },
        { x: 0.3, y: 0.7 },
        { x: 0.2, y: 0.9 },
      ],
    },
    {
      height: 0.2,
      kind: "image",
      src: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=",
      width: 0.2,
      x: 0.7,
      y: 0.7,
    },
  ],
  kind: "canvasScene",
  reference: { kind: "screen" },
} as const;

export default scene;
