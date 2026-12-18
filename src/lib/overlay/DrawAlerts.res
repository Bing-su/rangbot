module Canvas = OverlayCanvas
module Paint = TimelinePaint
module Alerts = OverlayVisibility

type measuredLine = {text: string, width: float}
type textLayout = {lines: array<measuredLine>, width: float, height: float}
type prepared = {
  text: string,
  severity: Alerts.severity,
  lines: array<measuredLine>,
  lineHeight: float,
  font: string,
  color: string,
  icon: option<Canvas.image>,
  countdown: option<string>,
  countdownBelow: bool,
  clock: option<Canvas.image>,
  graphic: option<Canvas.element>,
  width: float,
  textHeight: float,
  failed: bool,
  background: string,
}
type row = {alert: prepared, top: float, graphicSize: float}
type reservation = {alert: prepared, height: float}
type layout = {rows: array<row>, top: float, hidden: int, showOverflow: bool}
type dimensions = {width: float, height: float}
type surfaceSizes = {alerts: dimensions}
type surfaceOpacity = {background: float, content: float}
type opacities = {alerts: surfaceOpacity}
type timer = Inline | Below | Hidden

@get external scalePercent: OverlayPreview.frame => float = "scale"
@get external surfaceSizes: OverlayPreview.frame => surfaceSizes = "surfaceSizes"
@get external surfaceOpacity: OverlayPreview.frame => opacities = "surfaceOpacity"
@get external heightLimit: OverlayPreview.frame => option<float> = "maximumHeight"
@get external font: Canvas.context => string = "font"
type measurementKey = (string, string, float, float)
@val @scope("JSON") external textKey: measurementKey => string = "stringify"
type numberFormat
@new @scope("Intl") external numberFormat: option<string> => numberFormat = "NumberFormat"
@send external numberText: (numberFormat, int) => string = "format"

let standardFont = "600 20px " ++ OverlayTheme.font
let compactFont = "600 16px " ++ OverlayTheme.font
let standardLineHeight = 26.0
let compactLineHeight = 20.0
let textPadding = 8.0
let rowGap = 6.0
let countdownNumberWidth = 44.0
let countdownWidth = 12.0 +. 16.0 +. 6.0 +. countdownNumberWidth
let textCache = WeakMap.make()
let graphicCache = WeakMap.make()

let textLayout = (lines: array<measuredLine>, iconWidth, lineHeight): textLayout => {
  let width =
    lines->Array.reduceWithIndex(32.0, (width, line, index) =>
      Math.max(width, line.width +. (index == 0 ? iconWidth : 0.0) +. 18.0)
    )
  let height = Math.max(30.0, Int.toFloat(Array.length(lines)) *. lineHeight +. textPadding)
  {lines, width, height}
}

let measureLine = (context, text): measuredLine => {text, width: Paint.measure(context, text)}

let measureAlert = (context, text, iconWidth, width, lineHeight) => {
  let cache = switch textCache->WeakMap.get(context) {
  | Some(cache) => cache
  | None =>
    let cache = Map.make()
    textCache->WeakMap.set(context, cache)->WeakMap.ignore
    cache
  }
  let key = textKey((font(context), text, iconWidth, width))
  switch cache->Map.get(key) {
  | Some(layout) => layout
  | None =>
    let lines = WrapText.wrapText(context, text, width -. 28.0, iconWidth)
    let layout = textLayout(lines->Array.map(measureLine(context, _)), iconWidth, lineHeight)

    // Keep logical measurements across scale and theme changes without retaining every alert value.
    if cache->Map.size >= 64 {
      (cache->Map.keys->Iterator.next).value->Option.forEach(oldest =>
        cache->Map.delete(oldest)->ignore
      )
    }
    cache->Map.set(key, layout)
    layout
  }
}

let loadGraphic = (instruction, frame) => {
  let ratio = Math.max(DrawInstruction.pixelScale(None), scalePercent(frame) /. 100.0)
  let cache = switch graphicCache->WeakMap.get(instruction) {
  | Some(cache) => cache
  | None =>
    let cache = Map.make()
    graphicCache->WeakMap.set(instruction, cache)->WeakMap.ignore
    cache
  }
  let pending = switch cache->Map.get(ratio) {
  | Some(pending) => pending
  | None =>
    let canvas = Canvas.createCanvas()
    let pending =
      DrawInstruction.drawInstruction(
        canvas,
        instruction,
        Some(ratio),
      )->Promise.thenResolve(() => Some(canvas))
    cache->Map.set(ratio, pending)
    pending
  }
  pending->Promise.catch(_ => Promise.resolve(None))
}

let prepareAlert = async (alert, frame, measure, width, loadIcon) => {
  let severity = alert->Alerts.severity->Option.getOr(Alerts.Info)
  let palette = OverlayTheme.palette(frame)
  let color = switch severity {
  | Alarm => palette.severity.alarm
  | Alert => palette.severity.alert
  | Info => palette.severity.info
  }
  let sourceIcon = Alerts.icon(alert)
  let icon = switch sourceIcon {
  | Some(id) => await loadIcon(id, color)
  | None => None
  }
  let countdown = OverlayCountdown.alertCountdown(
    alert,
    frame->Alerts.timeOffset->Option.getOr(0.0),
    OverlayCountdown.language(frame),
  )
  let clock = switch countdown {
  | Some(_) => await loadIcon(CombatIcon.Clock, color)
  | None => None
  }
  let instruction = Alerts.instruction(alert)
  let graphic = switch instruction {
  | Some(instruction) => await loadGraphic(instruction, frame)
  | None => None
  }
  let iconWidth = Option.isNone(icon) ? 0.0 : 28.0
  let timerWidth = Option.isNone(countdown) ? 0.0 : countdownWidth
  let text = Alerts.text(alert)
  let layout = measureAlert(measure, text, iconWidth, width -. timerWidth, standardLineHeight)
  {
    text,
    severity,
    lines: layout.lines,
    lineHeight: standardLineHeight,
    font: standardFont,
    color,
    background: palette.alertBackground,
    icon,
    countdown,
    countdownBelow: false,
    clock,
    graphic,
    width: layout.width +. timerWidth,
    textHeight: layout.height,
    failed: (Option.isSome(sourceIcon) && Option.isNone(icon)) ||
    Option.isSome(countdown) && Option.isNone(clock) ||
    (Option.isSome(instruction) && Option.isNone(graphic)),
  }
}

let positionAlerts = (alerts, budget) => {
  let remaining = ref(budget)
  let top = ref(4.0)
  // Reserve space for text before fitting illustrations.
  let rows = alerts->Array.map(alert => {
    let size = Math.floor(Math.min(112.0, remaining.contents -. 8.0))
    let graphicSize = Option.isSome(alert.graphic) && size >= 56.0 ? size : 0.0
    let graphicHeight = graphicSize == 0.0 ? 0.0 : graphicSize +. 8.0
    remaining := remaining.contents -. graphicHeight
    let row = {alert, top: top.contents, graphicSize}
    top := top.contents +. (alert.textHeight +. rowGap +. graphicHeight)
    row
  })
  (rows, top.contents)
}

let truncateText = (layout: textLayout, measure, width, height) => {
  let maxLines = Float.toInt(
    Math.max(1.0, Math.floor((height -. textPadding) /. compactLineHeight)),
  )
  let visible = layout.lines->Array.slice(~start=0, ~end=maxLines - 1)
  let last = layout.lines->Array.get(maxLines - 1)->Option.mapOr("", line => line.text)
  visible->Array.push(measureLine(measure, Paint.ellipsize(measure, last, width -. 28.0)))
  textLayout(visible, 0.0, compactLineHeight)
}

let fitText = (alert, layout: textLayout, timer, icon): prepared => {
  let countdownBelow = timer == Below
  {
    ...alert,
    icon,
    font: compactFont,
    lineHeight: compactLineHeight,
    lines: layout.lines,
    width: switch timer {
    | Below => Math.max(layout.width, countdownWidth +. 6.0)
    | Inline => layout.width +. countdownWidth
    | Hidden => layout.width
    },
    textHeight: layout.height +. (countdownBelow ? compactLineHeight : 0.0),
    countdown: timer == Hidden ? None : alert.countdown,
    countdownBelow,
  }
}

let compactAlert = (alert, measure, width, height, allowTruncation) => {
  Canvas.font(measure, compactFont)
  let iconWidth = Option.isNone(alert.icon) ? 0.0 : 28.0
  let withIcon = measureAlert(measure, alert.text, iconWidth, width, compactLineHeight)
  let textOnly = measureAlert(measure, alert.text, 0.0, width, compactLineHeight)
  let timed = if Option.isNone(alert.countdown) {
    None
  } else {
    let iconChoices = Option.isNone(alert.icon) ? [None] : [alert.icon, None]
    iconChoices->Array.findMap(icon => {
      let padding = Option.isNone(icon) ? 0.0 : iconWidth
      let inline = measureAlert(
        measure,
        alert.text,
        padding,
        width -. countdownWidth,
        compactLineHeight,
      )
      let full = Option.isNone(icon) ? textOnly : withIcon
      if inline.height <= height {
        Some(fitText(alert, inline, Inline, icon))
      } else if full.height +. compactLineHeight <= height {
        Some(fitText(alert, full, Below, icon))
      } else {
        None
      }
    })
  }
  switch timed {
  | Some(_) as fitted => fitted
  | None if withIcon.height <= height => Some(fitText(alert, withIcon, Hidden, alert.icon))
  | None if textOnly.height <= height => Some(fitText(alert, textOnly, Hidden, None))
  | None if allowTruncation =>
    Some(fitText(alert, truncateText(textOnly, measure, width, height), Hidden, None))
  | None => None
  }
}

let minimumAlertHeight = (alert, measure, width, available) => {
  let text = measureAlert(measure, alert.text, 0.0, width, compactLineHeight).height
  let minimum = Math.min(alert.textHeight, text)
  switch alert.countdown {
  | None => minimum
  | Some(_) =>
    let inline = measureAlert(measure, alert.text, 0.0, width -. countdownWidth, compactLineHeight)
    let timed = Math.minMany([alert.textHeight, text +. compactLineHeight, inline.height])
    timed <= available ? timed : minimum
  }
}

let reserveAlerts = (alerts, maximumHeight, measure, width) => {
  let selected: array<reservation> = []
  let remaining = ref(maximumHeight -. 4.0)
  let omittedSeverity = ref(None)
  Canvas.font(measure, compactFont)
  let count = alerts->Array.length
  let index = ref(0)
  while index.contents < count && !(remaining.contents < 30.0 +. rowGap) {
    let alert = alerts->Array.getUnsafe(index.contents)
    let omittedHigherPriority =
      omittedSeverity.contents->Option.mapOr(false, severity =>
        Alerts.severityRank(alert.severity) > Alerts.severityRank(severity)
      )
    if omittedHigherPriority {
      index := count
    } else {
      let first = index.contents == 0
      let canCompact = first || alert.severity != Alerts.Info
      let available = remaining.contents -. rowGap
      let minimum = canCompact
        ? minimumAlertHeight(alert, measure, width, available)
        : alert.textHeight
      if minimum +. rowGap > remaining.contents && !first {
        omittedSeverity := Some(alert.severity)
      } else {
        let height = Math.min(minimum, available)
        selected->Array.push({alert, height})
        remaining := remaining.contents -. (height +. rowGap)
      }
      index := index.contents + 1
    }
  }
  (selected, remaining.contents)
}

let fitAlerts = (prepared, maximumHeight, measure, width): layout => {
  let (selected, budget) = reserveAlerts(prepared, maximumHeight, measure, width)
  let remaining = ref(budget)
  let fitted = []
  selected->Array.forEachWithIndex(({alert, height}, index) => {
    let available = height +. remaining.contents
    let alert =
      alert.textHeight <= available
        ? Some(alert)
        : compactAlert(alert, measure, width, available, index == 0)
    alert->Option.forEach(alert => {
      fitted->Array.push(alert)
      remaining := available -. alert.textHeight
    })
  })
  let hidden = prepared->Array.length - fitted->Array.length
  let showOverflow = hidden > 0 && remaining.contents >= 20.0
  let budget = remaining.contents -. (showOverflow ? 20.0 : 0.0)
  let (rows, top) = positionAlerts(fitted, budget)
  {rows, top, hidden, showOverflow}
}

let paintLine = (context, {alert, top}: row, line: measuredLine, index, width) => {
  let iconWidth = Option.isSome(alert.icon) && index == 0 ? 28.0 : 0.0
  let timerWidth = Option.isNone(alert.countdown) || alert.countdownBelow ? 0.0 : countdownWidth
  let x = (width -. timerWidth -. line.width -. iconWidth) /. 2.0
  let y = top +. (alert.lineHeight /. 2.0 +. 4.0) +. Int.toFloat(index) *. alert.lineHeight
  if index == 0 {
    alert.icon->Option.forEach(image => Canvas.image(context, image, x, y -. 10.0, 20.0, 20.0))
  }
  Canvas.strokeStyle(context, "#101318")
  Canvas.strokeText(context, line.text, x +. iconWidth, y)
  Canvas.fillStyle(context, alert.color)
  Canvas.text(context, line.text, x +. iconWidth, y)
}

let paintBackground = (context, {alert, top, graphicSize}: row, width) => {
  let left = (width -. alert.width) /. 2.0
  Canvas.fillStyle(context, alert.background)
  Canvas.beginPath(context)
  Canvas.roundRect(context, left, top, alert.width, alert.textHeight, 3.0)
  Canvas.fill(context)
  if graphicSize > 0.0 {
    Canvas.rect(
      context,
      (width -. graphicSize) /. 2.0,
      top +. alert.textHeight +. 4.0,
      graphicSize,
      graphicSize,
    )
  }
}

let paintCountdown = (context, {alert, top}: row, width, countdown) => {
  let x = (width +. alert.width) /. 2.0 -. 9.0 -. (countdownWidth -. 12.0)
  let inset = alert.countdownBelow
    ? Int.toFloat(Array.length(alert.lines)) *. alert.lineHeight
    : 0.0
  let y = top +. alert.lineHeight /. 2.0 +. 4.0 +. inset
  alert.clock->Option.forEach(image => {
    Canvas.save(context)
    Canvas.alpha(context, Canvas.getAlpha(context) *. 0.8)
    Canvas.image(context, image, x, y -. 8.0, 16.0, 16.0)
    Canvas.restore(context)
  })
  let right = x +. 22.0 +. countdownNumberWidth
  Canvas.font(context, "600 18px " ++ OverlayTheme.numberFont)
  Canvas.textAlign(context, "right")
  Canvas.strokeStyle(context, "#101318")
  Canvas.fillStyle(context, alert.color)
  Canvas.strokeFittedText(context, countdown, right, y, countdownNumberWidth)
  Canvas.fittedText(context, countdown, right, y, countdownNumberWidth)
  Canvas.textAlign(context, "left")
}

let paintAlert = (context, row: row, width) => {
  Canvas.font(context, row.alert.font)
  row.alert.lines->Array.forEachWithIndex((line, index) =>
    paintLine(context, row, line, index, width)
  )
  row.alert.countdown->Option.forEach(countdown => paintCountdown(context, row, width, countdown))
  let size = row.graphicSize
  if size > 0.0 {
    row.alert.graphic->Option.forEach(graphic =>
      Canvas.paintLayer(
        context,
        graphic,
        (width -. size) /. 2.0,
        row.top +. row.alert.textHeight +. 4.0,
        size,
        size,
      )
    )
  }
}

let drawAlerts = async (canvas, frame, loadIcon: Canvas.iconLoader) => {
  let scale = scalePercent(frame) /. 100.0
  let size = surfaceSizes(frame).alerts
  let width = size.width /. scale
  let measure = switch Canvas.measureContext(canvas) {
  | Some(measure) => measure
  | None => JsError.throwWithMessage("Canvas is unavailable")
  }
  Canvas.font(measure, standardFont)
  let visible = Alerts.visibleAlerts(frame)
  let prepared = await visible
  ->Array.map(alert => prepareAlert(alert, frame, measure, width, loadIcon))
  ->Promise.all
  let maximumHeight = Math.min(
    frame->heightLimit->Option.getOr(1600.0 /. scale),
    size.height /. scale,
  )
  let layout = fitAlerts(prepared, maximumHeight, measure, width)
  let height = visible->Array.length == 0 ? 1.0 : maximumHeight
  let context = Canvas.canvasContext(canvas, width, height, scale)
  let opacity = surfaceOpacity(frame).alerts
  Canvas.alpha(context, opacity.background /. 100.0)
  layout.rows->Array.forEach(row => paintBackground(context, row, width))
  Canvas.alpha(context, 1.0)
  Canvas.paintContent(canvas, context, scale, opacity.content, foreground => {
    Canvas.textAlign(foreground, "left")
    Canvas.textBaseline(foreground, "middle")
    Canvas.lineJoin(foreground, "round")
    Canvas.lineWidth(foreground, 2.0)
    layout.rows->Array.forEach(row => paintAlert(foreground, row, width))
    if layout.showOverflow {
      Canvas.textAlign(foreground, "center")
      Canvas.fillStyle(foreground, "#f1f5f9")
      Canvas.font(foreground, "14px " ++ OverlayTheme.font)
      let count = numberText(numberFormat(OverlayCountdown.language(frame)), layout.hidden)
      Canvas.text(foreground, "… (+" ++ count ++ ")", width /. 2.0, layout.top +. 14.0)
    }
  })
  prepared->Array.some(alert => alert.failed)
}
