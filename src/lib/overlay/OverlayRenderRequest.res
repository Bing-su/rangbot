type options = {
  viewport?: OverlayTimelineLayout.timelineViewport,
  current: unit => bool,
}

let draw = (canvas, frame, surface, options: options) =>
  DrawOverlay.drawOverlay(
    OverlayCanvas.drawingCanvas(canvas),
    frame,
    Some(surface),
    Some({
      viewport: options.viewport,
      current: options.current,
    }),
  )

let drawDiagnostic = (canvas, frame) =>
  DrawOverlay.drawOverlay(OverlayCanvas.drawingCanvas(canvas), frame, None, None)
