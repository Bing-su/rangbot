module Canvas = OverlayCanvas
module Paint = TimelinePaint
module Layout = OverlayTimelineLayout
module Measure = OverlayTimelineMeasure
module Countdown = OverlayCountdown

type paintedRow = {row: OverlayRowMotion.shownRow, icon: option<Canvas.image>, failed: bool}
type surfaceOpacity = {background: float, content: float}
type surfaceOpacities = {timeline: surfaceOpacity}
@get external surfaceOpacity: OverlayPreview.frame => surfaceOpacities = "surfaceOpacity"

let rowIcon = (entry: OverlayRows.row) =>
  switch (entry.icon, entry.kind) {
  | (Some(_) as icon, _) => icon
  | (None, Some("option")) => Some(CombatIcon.Choice)
  | (None, Some("merge")) => Some(CombatIcon.Merge)
  | (None, Some("loop")) => Some(CombatIcon.Loop)
  | _ => None
  }

let loadRow = async (row: OverlayRowMotion.shownRow, palette: OverlayTheme.palette, loadIcon) => {
  let id = rowIcon(row.entry)
  let color = Paint.isTransition(id) ? palette.transition : palette.foreground
  let icon = switch id {
  | Some(id) => await loadIcon(id, color)
  | None => None
  }
  {row, icon, failed: Option.isSome(id) && Option.isNone(icon)}
}

let paintMarkerLabel = (context, row: OverlayRowMotion.shownRow, width, muted, accent) => {
  let y = row.top +. row.height /. 2.0
  let opacity = Canvas.getAlpha(context)
  Canvas.font(context, "12px " ++ OverlayTheme.font)
  Canvas.fillStyle(context, muted)
  row.previousMarker->Option.forEach(previous => {
    Canvas.alpha(context, opacity *. previous.opacity)
    Canvas.fittedText(context, previous.label, 34.0, y, width -. 46.0)
    Canvas.alpha(context, opacity *. (1.0 -. previous.opacity))
  })
  Canvas.fillStyle(context, accent)
  Canvas.fittedText(context, row.entry.label, 34.0, y, width -. 46.0)
  Canvas.alpha(context, opacity)
}

let paintMarker = ({context, frame, muted, width}: Paint.paint, {row, icon}: paintedRow) => {
  if row.entry.kind == Some("gap") {
    Canvas.font(context, "11px " ++ OverlayTheme.font)
    Canvas.fillStyle(context, muted)
    Canvas.textAlign(context, "center")
    Canvas.text(context, row.entry.label, width /. 2.0, row.top +. row.height /. 2.0)
    Canvas.textAlign(context, "left")
  } else {
    let palette = OverlayTheme.palette(frame)
    Canvas.fillStyle(context, palette.border)
    Canvas.rect(context, 10.0, row.top +. 1.0, width -. 20.0, 0.5)
    icon->Option.forEach(image =>
      Canvas.image(context, image, 12.0, row.top +. row.height /. 2.0 -. 7.0, 14.0, 14.0)
    )
    let accent = Paint.isTransition(rowIcon(row.entry)) ? palette.transition : muted
    paintMarkerLabel(context, row, width, muted, accent)
  }
}

let paintEventCountdown = (
  {context, frame, width}: Paint.paint,
  row: OverlayRowMotion.shownRow,
  font,
  y,
) => {
  if row.sharesCountdown != Some(true) {
    if row.entry.originBasis == Some("scheduled") && row.entry.relative != Some(true) {
      Canvas.fillStyle(context, OverlayTheme.palette(frame).forecast)
    }
    Paint.paintCountdown(context, Countdown.countdown(frame, row.entry), font, width -. 12.0, y)
  }
}

let paintWrappedEvent = (paint: Paint.paint, {row, icon}: paintedRow, left, weight) => {
  let {context, frame, width} = paint
  let size = Math.min(
    Int.toFloat(Measure.eventFontSize(frame)),
    Math.floor((row.height -. 2.0) /. 2.0),
  )
  let timer = row.sharesCountdown == Some(true) ? "" : Countdown.countdown(frame, row.entry)
  let sizeStyle = weight ++ " " ++ Float.toString(size) ++ "px "
  let timerFont = sizeStyle ++ OverlayTheme.numberFont
  Canvas.font(context, timerFont)
  let timerWidth = timer == "" ? 0.0 : Paint.measure(context, timer) +. 8.0
  let secondWidth = width -. 24.0 -. timerWidth
  let firstWidth = width -. left -. 12.0
  Canvas.font(context, sizeStyle ++ OverlayTheme.font)
  let lines = WrapText.wrapText(context, row.entry.label, secondWidth, secondWidth -. firstWidth)
  let first = lines->Array.get(0)->Option.getOr("")
  let second = lines->Array.get(1)->Option.getOr("")
  let center = row.top +. row.height /. 2.0
  let firstY = center -. size /. 2.0
  let secondY = center +. size /. 2.0
  icon->Option.forEach(image => Canvas.image(context, image, 12.0, firstY -. 7.0, 16.0, 16.0))
  Canvas.text(context, first, left, firstY)
  if second != "" {
    let last =
      lines->Array.length <= 2 && Paint.measure(context, second) <= secondWidth
        ? second
        : Paint.ellipsize(context, second, secondWidth)
    Canvas.text(context, last, 12.0, secondY)
  }
  paintEventCountdown(paint, row, timerFont, secondY)
}

let rowWeight = (entry: OverlayRows.row, ordinal) =>
  entry.active == Some(true) ||
  entry.importance == Some("high") ||
  (entry.relative != Some(true) && ordinal < 2)
    ? "600"
    : "400"

let paintText = (paint: Paint.paint, painted: paintedRow, hasIcons) => {
  let {context, frame, foreground, muted, width, ?stackedLabel} = paint
  let {row, icon} = painted
  let entry = row.entry
  let lines = stackedLabel->Option.flatMap(label => label(entry))
  let lineHeight = Measure.stackedLineHeight(frame)
  let y = row.top +. (Option.isNone(lines) ? row.height /. 2.0 -. 1.0 : 3.0 +. lineHeight /. 2.0)
  let left = Measure.eventLabelStart(entry, hasIcons)
  let weight = row.focused == Some(true) ? "700" : rowWeight(entry, row.ordinal)
  let fontSize = Int.toString(Measure.eventFontSize(frame))
  let sizeStyle = weight ++ " " ++ fontSize ++ "px "
  Canvas.font(context, sizeStyle ++ OverlayTheme.font)
  let dim =
    entry.relative == Some(true) ||
    entry.route == Some("unresolved") ||
    (entry.importance == Some("low") && row.focused != Some(true) && row.ordinal >= 2)
  Canvas.fillStyle(context, dim ? muted : foreground)
  let timerWidth =
    row.sharesCountdown == Some(true) ? 12.0 : Measure.timeColumnWidth(context, frame, entry)
  let labelWidth = width -. left -. timerWidth
  if Option.isNone(row.width) && Paint.measure(context, entry.label) > labelWidth {
    paintWrappedEvent(paint, painted, left, weight)
  } else {
    icon->Option.forEach(image => Canvas.image(context, image, 12.0, y -. 7.0, 16.0, 16.0))
    switch lines {
    | None => Canvas.fittedText(context, entry.label, left, y, labelWidth)
    | Some(lines) =>
      lines->Array.forEachWithIndex((line, index) =>
        Canvas.text(context, line, left, y +. Int.toFloat(index) *. lineHeight)
      )
    }
    let lineCount = lines->Option.mapOr(0.0, lines => Int.toFloat(Array.length(lines)))
    paintEventCountdown(
      paint,
      row,
      sizeStyle ++ OverlayTheme.numberFont,
      y +. lineCount *. lineHeight,
    )
  }
}

let paintRowGuides = ({context, frame}: Paint.paint, row: OverlayRowMotion.shownRow) => {
  if row.sharesCountdown == Some(true) {
    Canvas.fillStyle(context, OverlayTheme.palette(frame).border)
    Canvas.rect(context, 6.0, row.top, 2.0, row.height -. 2.0)
  }
  if row.entry.loopMember == Some(true) {
    Canvas.fillStyle(context, OverlayTheme.palette(frame).border)
    Canvas.rect(context, 3.0, row.top, 1.0, row.height)
  }
}

let paintProgressBar = (
  {context, frame, width}: Paint.paint,
  row: OverlayRowMotion.shownRow,
  remaining,
  focused,
) => {
  let entry = row.entry
  let palette = OverlayTheme.palette(frame)
  let accent = focused ? palette.focus : palette.progress
  let horizon = Countdown.progressRange(entry, Countdown.options(frame))
  switch (horizon, remaining) {
  | (Some(horizon), Some(remaining)) if row.sharesCountdown != Some(true) && remaining <= horizon =>
    let filled = (width -. 12.0) *. Math.min(1.0, remaining /. Math.max(1.0, horizon))
    if entry.active == Some(true) {
      Canvas.strokeStyle(context, accent)
      Canvas.strokeRect(context, 6.5, row.top +. 0.5, width -. 13.0, row.height -. 3.0)
    }
    if !focused {
      Canvas.fillStyle(context, palette.track)
      Canvas.rect(context, 6.0, row.top, width -. 12.0, row.height -. 2.0)
      let visible = 0.35 +. 0.65 *. Math.min(1.0, (horizon -. remaining) /. 4000.0)
      Canvas.alpha(context, Canvas.getAlpha(context) *. visible)
    }
    Canvas.fillStyle(context, focused ? palette.focusFill : palette.progressFill)
    Canvas.rect(context, 6.0, row.top, filled, row.height -. 2.0)
    Canvas.fillStyle(context, accent)
    Canvas.rect(context, 6.0, row.top +. row.height -. 3.0, filled, 2.0)
  | _ => ()
  }
}

let paintProgressLayer = (
  paint: Paint.paint,
  row: OverlayRowMotion.shownRow,
  remaining,
  focused,
  amount,
) => {
  if !(amount <= 0.0) {
    let {context, frame, width} = paint
    let palette = OverlayTheme.palette(frame)
    let opacity = Canvas.getAlpha(context)
    Canvas.alpha(context, opacity *. amount)
    if focused {
      Canvas.fillStyle(context, palette.focusTrack)
      Canvas.rect(context, 6.0, row.top, width -. 12.0, row.height -. 2.0)
      Canvas.fillStyle(context, palette.focus)
      Canvas.rect(context, 6.0, row.top, 3.0, row.height -. 2.0)
    }
    paintProgressBar(paint, row, remaining, focused)
    Canvas.alpha(context, opacity)
  }
}

let paintEvent = (paint: Paint.paint, painted: paintedRow, hasIcons) => {
  let row = painted.row
  let offset = paint.frame->Countdown.timeOffset->Option.getOr(0.0)
  let remaining = Countdown.remainingTime(row.entry, offset)
  let focus = row.focusAmount->Option.getOr(row.focused == Some(true) ? 1.0 : 0.0)
  paintRowGuides(paint, row)
  paintProgressLayer(paint, row, remaining, false, 1.0 -. focus)
  paintProgressLayer(paint, row, remaining, true, focus)
  paintText(paint, painted, hasIcons)
}

let paintSelection = ({context, frame, width}: Paint.paint, row: OverlayRowMotion.shownRow) => {
  let emphasis = row.emphasis->Option.getOr(0.0)
  if !(emphasis <= 0.0) && !Paint.structureHidden(frame) {
    let palette = OverlayTheme.palette(frame)
    let opacity = Canvas.getAlpha(context)
    Canvas.alpha(context, opacity *. emphasis)
    if row.focused != Some(true) {
      Canvas.fillStyle(context, palette.transitionFill)
      Canvas.rect(context, 6.0, row.top, width -. 12.0, row.height -. 2.0)
    }
    Canvas.fillStyle(context, palette.transition)
    Canvas.rect(context, width -. 9.0, row.top, 3.0, row.height -. 2.0)
    Canvas.alpha(context, opacity)
  }
}

let paintRow = (paint: Paint.paint, painted: paintedRow, hasIcons, geometry) => {
  let row = painted.row
  let context = paint.context
  Canvas.save(context)
  Canvas.alpha(context, row.opacity->Option.getOr(1.0))
  Canvas.translate(context, row.left->Option.getOr(0.0), 0.0)
  let stackedLabel =
    row.width == Some(paint.width)
      ? geometry->Option.map((geometry: Measure.geometry) => geometry.stackedLabel)
      : None
  let paint = {...paint, width: row.width->Option.getOr(paint.width), ?stackedLabel}
  paintSelection(paint, row)
  if TimelineOrder.isMarker(row.entry) {
    paintMarker(paint, painted)
  } else {
    paintEvent(paint, painted, hasIcons)
  }
  Canvas.restore(context)
}

let loadTitleIcon = (frame, loadIcon, icon, color) =>
  Paint.title(frame)->Option.isSome ? loadIcon(icon, color) : Promise.resolve(None)

let drawTimeline = async (canvas, frame, loadIcon: Canvas.iconLoader, viewport, current) => {
  let {scale, width, height, hasIcons, geometry, visible} = switch viewport {
  | Some(viewport) => viewport
  | None => Layout.timelineViewport(canvas, frame)
  }
  let motion =
    height == 1.0
      ? OverlayTimelineMotion.staticPlan(canvas, visible.rows)
      : OverlayTimelineMotion.planMotion(
          canvas,
          frame,
          visible.rows,
          width,
          Some(visible.pastSlots),
          Some(visible.minimumTop),
        )
  let options = frame->Countdown.options->Option.getOr(Countdown.timelineOptions.defaults)
  let notices = options.structure ? motion.notices : []
  let palette = OverlayTheme.palette(frame)
  let (rows, timer, clock, noticeIcons) = await Promise.all4((
    motion.rows->Array.map(row => loadRow(row, palette, loadIcon))->Promise.all,
    loadTitleIcon(frame, loadIcon, CombatIcon.Timer, palette.foreground),
    loadTitleIcon(frame, loadIcon, CombatIcon.Clock, palette.muted),
    notices
    ->Array.map(notice => {
      let icon = notice.OverlayTimelineMotion.signal.icon
      let color = Paint.isTransition(Some(icon)) ? palette.transition : palette.progress
      loadIcon(icon, color)
    })
    ->Promise.all,
  ))
  let isCurrent = current->Option.mapOr(true, check => check())
  if !isCurrent {
    false
  } else {
    let context = Canvas.canvasContext(canvas, width, height, scale)
    if height == 1.0 {
      motion.commit()
      false
    } else {
      let opacity = surfaceOpacity(frame).timeline
      Canvas.alpha(context, opacity.background /. 100.0)
      Canvas.fillStyle(context, palette.background)
      Canvas.rect(context, 0.0, 0.0, width, height)
      Canvas.alpha(context, 1.0)
      Canvas.paintContent(canvas, context, scale, opacity.content, context => {
        let paint: Paint.paint = {
          context,
          frame,
          foreground: palette.foreground,
          muted: palette.muted,
          width,
        }
        Canvas.textBaseline(context, "middle")
        Paint.paintHeader(paint, timer, clock, visible.missingPaths)
        Paint.paintNotice(paint, notices, noticeIcons, visible.missingPaths)
        if visible.showNow {
          Paint.paintNow(paint, visible.headerBottom, Int.toFloat(visible.pastSlots), motion.past)
        }
        rows->Array.forEach(row => paintRow(paint, row, hasIcons, geometry))
      })
      motion.commit()
      rows->Array.some(row => row.failed)
    }
  }
}
