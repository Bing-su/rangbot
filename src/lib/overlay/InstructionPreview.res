module Canvas = OverlayCanvas

@val external listen: (string, unit => unit) => unit = "addEventListener"
@val external unlisten: (string, unit => unit) => unit = "removeEventListener"

@react.component
let make = (
  ~instruction: DiagnosticPreview.instruction,
  ~errorText: string,
  ~lang: option<string>,
  ~text: string,
) => {
  let canvas = React.useRef(Nullable.null)
  let (failed, setFailed) = React.useState(() => false)
  React.useLayoutEffect1(() => {
    canvas.current
    ->Nullable.toOption
    ->Option.map(element => {
      let target = OverlayPreview.asCanvas(element)->Canvas.previewCanvas
      let generation = ref(0)
      let render = async () => {
        generation := generation.contents + 1
        let current = generation.contents
        let scratch = Canvas.createCanvas()
        let targetSize = Canvas.drawingCanvas(target)
        let scratchSize = Canvas.drawingCanvas(scratch)
        target
        ->Canvas.context2d
        ->Nullable.toOption
        ->Option.forEach(
          ctx => Canvas.clear(ctx, 0.0, 0.0, Canvas.width(targetSize), Canvas.height(targetSize)),
        )
        try {
          await DrawInstruction.drawInstruction(scratch, instruction, None)
          if current == generation.contents {
            Canvas.sizeWidth(target, Canvas.width(scratchSize))
            Canvas.sizeHeight(target, Canvas.height(scratchSize))
            target
            ->Canvas.context2d
            ->Nullable.toOption
            ->Option.forEach(ctx => Canvas.copy(ctx, scratch, 0.0, 0.0))
            setFailed(_ => false)
          }
        } catch {
        | _ =>
          if current == generation.contents {
            setFailed(_ => true)
          }
        }
      }
      let redraw = () => render()->ignore
      redraw()
      listen("resize", redraw)
      () => {
        // A detached or superseded canvas must not publish pending image decodes.
        generation := generation.contents + 1
        unlisten("resize", redraw)
      }
    })
  }, [instruction])

  <div className="flex max-w-xs items-center gap-3 rounded-md bg-slate-950/90 p-3 text-slate-50">
    <canvas ref={ReactDOM.Ref.domRef(canvas)} ariaHidden=true className="h-28 w-28 shrink-0" />
    <div>
      <p lang=?lang className="min-w-0 text-sm font-medium leading-snug [overflow-wrap:anywhere]">
        {React.string(text)}
      </p>
      {failed ? <p role="status"> {React.string(errorText)} </p> : React.null}
    </div>
  </div>
}
