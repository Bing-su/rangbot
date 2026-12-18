module Canvas = OverlayCanvas
open Instruction
@get external naturalWidth: Canvas.image => float = "naturalWidth"
@get external naturalHeight: Canvas.image => float = "naturalHeight"
@send external observeRejection: (promise<Canvas.image>, unknown => unit) => promise<unit> = "catch"
@val @scope("globalThis") external devicePixelRatio: option<float> = "devicePixelRatio"

let size = baseSize
let pi = CompassGeometry.pi
let fullTurn = pi *. 2.0
let imageCache = Map.make()

let color = role =>
  switch role {
  | Danger => "#ef4444"
  | Neutral => "#f8fafc"
  | Safe => "#86d4bb"
  }

let northPosition = north =>
  switch north {
  | Bottom => (56.0, 104.0)
  | Left => (8.0, 56.0)
  | Right => (104.0, 56.0)
  | Top => (56.0, 8.0)
  }

let decodeImage = async source => {
  let image = Canvas.createImage()
  Canvas.imageSource(image, source)
  await Canvas.decodeImage(image)
  if naturalWidth(image) > 2048.0 || naturalHeight(image) > 2048.0 {
    JsError.throwWithMessage("Instruction image is too large")
  }
  image
}

// Share in-flight decoding and allow a failed image to be retried.
let loadImage = source =>
  switch imageCache->Map.get(source) {
  | Some(pending) => pending
  | None =>
    if imageCache->Map.size >= 32 {
      (imageCache->Map.keys->Iterator.next).value->Option.forEach(oldest =>
        imageCache->Map.delete(oldest)->ignore
      )
    }
    let pending = decodeImage(source)
    imageCache->Map.set(source, pending)
    pending
    ->observeRejection(_ => {
      if imageCache->Map.get(source)->Option.mapOr(false, current => current === pending) {
        imageCache->Map.delete(source)->ignore
      }
    })
    ->Promise.ignore
    pending
  }

let moveTo = (context, point: point) => Canvas.move(context, point.x *. size, point.y *. size)
let lineTo = (context, point: point) => Canvas.line(context, point.x *. size, point.y *. size)

let paintArrow = (context, last: point, previous: point) => {
  // The arrow follows the final segment of the path.
  let angle = CompassGeometry.atan2(last.y -. previous.y, last.x -. previous.x)
  let length = size *. 0.09
  let endX = last.x *. size
  let endY = last.y *. size
  Canvas.beginPath(context)
  [angle -. pi /. 6.0, angle +. pi /. 6.0]->Array.forEach(angle => {
    Canvas.move(context, endX, endY)
    Canvas.line(context, endX -. length *. Math.cos(angle), endY -. length *. Math.sin(angle))
  })
  Canvas.stroke(context)
}

let paintPath = (context, points, role, width) => {
  let length = points->Array.length
  switch (points->Array.get(0), points->Array.get(length - 1), points->Array.get(length - 2)) {
  | (Some(first), Some(last), Some(previous)) =>
    Canvas.strokeStyle(context, color(role))
    Canvas.lineWidth(context, width *. size)
    Canvas.lineJoin(context, "round")
    Canvas.lineCap(context, "round")
    Canvas.beginPath(context)
    moveTo(context, first)
    points->Array.slice(~start=1)->Array.forEach(lineTo(context, _))
    Canvas.stroke(context)
    paintArrow(context, last, previous)
  | _ => JsError.throwWithMessage("Invalid path")
  }
}

// Commands are drawn in author-provided order so overlaps are predictable.
let drawElement = (context, element, prepared) =>
  switch element {
  | Rect({color, x, y, width, height}) =>
    Canvas.fillStyle(context, color)
    Canvas.rect(context, x *. size, y *. size, width *. size, height *. size)
  | Circle({color, x, y, radius}) =>
    Canvas.fillStyle(context, color)
    Canvas.beginPath(context)
    Canvas.arc(context, x *. size, y *. size, radius *. size, 0.0, fullTurn)
    Canvas.fill(context)
  | Line({color, from, to, width}) =>
    Canvas.strokeStyle(context, color)
    Canvas.lineWidth(context, width *. size)
    Canvas.beginPath(context)
    moveTo(context, from)
    lineTo(context, to)
    Canvas.stroke(context)
  | Polygon({color, points}) =>
    Canvas.fillStyle(context, color)
    Canvas.beginPath(context)
    points->Array.forEachWithIndex((point, index) =>
      index == 0 ? moveTo(context, point) : lineTo(context, point)
    )
    Canvas.closePath(context)
    Canvas.fill(context)
  | Sector({role, center, radius, startDegrees, endDegrees}) =>
    let start = startDegrees *. pi /. 180.0 -. pi /. 2.0
    let finish = endDegrees *. pi /. 180.0 -. pi /. 2.0
    let finish = finish <= start ? finish +. fullTurn : finish
    Canvas.fillStyle(context, color(role))
    Canvas.beginPath(context)
    moveTo(context, center)
    Canvas.arc(context, center.x *. size, center.y *. size, radius *. size, start, finish)
    Canvas.closePath(context)
    Canvas.fill(context)
  | Marker({role, position, radius, ?label}) =>
    let x = position.x *. size
    let y = position.y *. size
    let radius = radius *. size
    Canvas.fillStyle(context, color(role))
    Canvas.beginPath(context)
    Canvas.arc(context, x, y, radius, 0.0, fullTurn)
    Canvas.fill(context)
    label->Option.forEach(text => {
      Canvas.fillStyle(context, "#0f172a")
      let fontSize = min(18.0, radius)->Float.toString
      Canvas.font(context, "700 " ++ fontSize ++ "px sans-serif")
      Canvas.textAlign(context, "center")
      Canvas.textBaseline(context, "middle")
      Canvas.fittedText(context, text, x, y, radius *. 1.6)
    })
  | Path({role, points, width}) => paintPath(context, points, role, width)
  | Image({x, y, width, height}) =>
    switch prepared {
    | Some(image) =>
      Canvas.image(context, image, x *. size, y *. size, width *. size, height *. size)
    | None => JsError.throwWithMessage("Instruction image unavailable")
    }
  }

let pixelScale = ratio =>
  switch ratio {
  | Some(scale) => scale
  | None =>
    switch devicePixelRatio {
    | Some(scale) if scale != 0.0 && !Float.isNaN(scale) => scale
    | _ => 1.0
    }
  }

// A scene is committed only after all of its local images decode.
let drawInstruction = async (canvas, instruction: scene, pixelRatio) => {
  let scale = pixelScale(pixelRatio)
  let {elements, reference} = instruction
  let prepared = await elements
  ->Array.map(async element =>
    switch element {
    | Image({src}) => Some(await loadImage(src))
    | _ => None
    }
  )
  ->Promise.all
  switch Canvas.context2d(canvas)->Nullable.toOption {
  | None => JsError.throwWithMessage("Canvas is unavailable")
  | Some(context) =>
    Canvas.sizeWidth(canvas, size *. scale)
    Canvas.sizeHeight(canvas, size *. scale)
    Canvas.scale(context, scale, scale)
    elements->Array.forEachWithIndex((element, index) => {
      Canvas.save(context)
      drawElement(context, element, prepared->Array.get(index)->Option.flatMap(image => image))
      Canvas.restore(context)
    })
    switch reference {
    | Screen(_) => ()
    | Arena({north}) =>
      let (x, y) = northPosition(north)
      Canvas.fillStyle(context, "#f8fafc")
      Canvas.font(context, "600 12px sans-serif")
      Canvas.textAlign(context, "center")
      Canvas.textBaseline(context, "middle")
      Canvas.text(context, "N", x, y)
    }
  }
}
