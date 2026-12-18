module Canvas = OverlayCanvas

type timelineOptions = {structure?: bool}

@get external title: OverlayPreview.frame => option<string> = "title"
@get external elapsedMs: OverlayPreview.frame => option<float> = "elapsedMs"
@get external timeOffsetMs: OverlayPreview.frame => option<float> = "timeOffsetMs"
@get external language: OverlayPreview.frame => option<string> = "language"
@get
external status: OverlayPreview.frame => option<OverlayTimelineStatus.status> = "timelineStatus"
@get external options: OverlayPreview.frame => option<timelineOptions> = "timelineOptions"

let structureHidden = frame =>
  frame->options->Option.mapOr(false, options => options.structure == Some(false))

type paint = {
  context: Canvas.context,
  frame: OverlayPreview.frame,
  foreground: string,
  muted: string,
  width: float,
  stackedLabel?: OverlayRows.row => option<array<string>>,
}

let isTransition = icon =>
  switch icon {
  | Some(CombatIcon.Selected | CombatIcon.Loop | CombatIcon.Merge) => true
  | _ => false
  }

let measure = (context, text) => WrapText.measure(context, text).width

let ellipsize = (context, value, width) => {
  let letters = WrapText.characters(value)
  let candidate = () => letters->Array.join("")->String.trimEnd ++ "…"
  while letters->Array.length > 0 && measure(context, candidate()) > width {
    letters->Array.pop->ignore
  }
  candidate()
}

let paintCountdown = (context, text, font, right, y) => {
  Canvas.textAlign(context, "right")
  Canvas.font(context, font)
  Canvas.text(context, text, right, y)
  Canvas.textAlign(context, "left")
}

let elapsedLabel = frame => {
  let elapsed = frame->elapsedMs->Option.getOr(0.0)
  let offset = frame->timeOffsetMs->Option.getOr(0.0)
  let seconds = Math.floor((elapsed +. offset) /. 1000.0)
  let minutes = Math.floor(seconds /. 60.0)
  let secondOfMinute = Float.mod(seconds, 60.0)
  let part = value => value->Float.toString->String.padStart(2, "0")
  part(minutes) ++ ":" ++ part(secondOfMinute)
}

let paintHeader = ({context, frame, foreground, width}: paint, timer, clock, missingPaths) =>
  frame
  ->title
  ->Option.forEach(title => {
    Canvas.font(context, "600 14px " ++ OverlayTheme.font)
    Canvas.fillStyle(context, foreground)
    Canvas.fittedText(context, title, 12.0, 19.0, width -. 100.0)
    Canvas.textAlign(context, "right")
    Canvas.font(context, "600 14px " ++ OverlayTheme.numberFont)
    let elapsed = elapsedLabel(frame)
    Canvas.text(context, elapsed, width -. 12.0, 13.0)
    timer->Option.forEach(image =>
      Canvas.image(context, image, width -. 31.0 -. measure(context, elapsed), 6.0, 14.0, 14.0)
    )
    clock->Option.forEach(image => Canvas.image(context, image, width -. 26.0, 25.0, 14.0, 14.0))
    Canvas.textAlign(context, "left")
    missingPaths->Option.forEach(text => {
      Canvas.font(context, "12px " ++ OverlayTheme.font)
      Canvas.fillStyle(context, OverlayTheme.palette(frame).muted)
      Canvas.fittedText(context, text, 12.0, 34.0, width -. 100.0)
    })
  })

let paintNow = ({context, width, frame, muted}: paint, top, slots, past) => {
  let pastRowHeight = OverlayTimelineLayout.pastRowHeight
  let language = frame->language->Option.getOr("en")
  past->Array.forEachWithIndex(({label, age, opacity}: OverlayTimelineMotion.pastRow, index) => {
    let y = top +. (slots -. Int.toFloat(index) -. 0.5) *. pastRowHeight
    Canvas.alpha(context, opacity)
    Canvas.font(context, "12px " ++ OverlayTheme.font)
    Canvas.fillStyle(context, muted)
    let maxWidth = width -. 90.0
    let label = measure(context, label) > maxWidth ? ellipsize(context, label, maxWidth) : label
    Canvas.text(context, label, 12.0, y)
    let age = OverlayCountdown.formatNumber(language, age /. 1000.0, 1)
    paintCountdown(context, "−" ++ age, "12px " ++ OverlayTheme.numberFont, width -. 12.0, y)
  })
  Canvas.alpha(context, 1.0)
  let y = top +. slots *. pastRowHeight +. OverlayTimelineLayout.nowLineHeight /. 2.0
  let label = frame->status->Option.mapOr("", status => status.nowLabel)
  Canvas.font(context, "600 11px " ++ OverlayTheme.font)
  Canvas.fillStyle(context, OverlayTheme.palette(frame).progress)
  Canvas.text(context, label, 12.0, y)
  let left = 20.0 +. measure(context, label)
  Canvas.rect(context, left, y, Math.max(0.0, width -. left -. 12.0), 1.0)
}

let paintBadge = (
  context,
  palette: OverlayTheme.palette,
  notice: OverlayTimelineMotion.shownNotice,
  noticeIcon,
  text,
  left,
  right,
) => {
  let available = right -. left -. 18.0
  if available <= 0.0 {
    left
  } else {
    let transition = isTransition(Some(notice.signal.icon))
    let measured = measure(context, text)
    let size = Math.min(available, measured)
    let x = right -. size
    if notice.highlight > 0.0 {
      Canvas.alpha(context, notice.highlight)
      Canvas.fillStyle(context, transition ? palette.transitionFill : palette.progressFill)
      Canvas.rect(context, x -. 18.0, 24.0, size +. 22.0, 18.0)
      Canvas.alpha(context, 1.0)
    }
    noticeIcon->Option.forEach(image => Canvas.image(context, image, x -. 17.0, 26.0, 13.0, 13.0))
    let accent = transition ? palette.transition : palette.progress
    Canvas.fillStyle(context, transition || notice.highlight > 0.0 ? accent : palette.foreground)
    Canvas.text(context, measured <= available ? text : ellipsize(context, text, size), x, 33.0)
    x -. 26.0
  }
}

let noticeWidth = (context, notices) =>
  notices->Array.reduceWithIndex(0.0, (
    required,
    {signal}: OverlayTimelineMotion.shownNotice,
    index,
  ) =>
    if index == 0 || signal.persistent == Some(true) {
      required +. (measure(context, signal.label) +. 26.0)
    } else {
      required
    }
  )

let paintNotice = ({context, frame, width}: paint, notices, noticeIcons, missingPaths) => {
  if frame->title->Option.isSome && !structureHidden(frame) {
    let palette = OverlayTheme.palette(frame)
    Canvas.font(context, "600 12px " ++ OverlayTheme.font)
    let left = missingPaths->Option.mapOr(12.0, text => 20.0 +. measure(context, text))
    let right = ref(width -. 32.0)
    let compact = noticeWidth(context, notices) > right.contents -. left +. 8.0
    notices->Array.forEachWithIndex((notice: OverlayTimelineMotion.shownNotice, index) => {
      let signal = notice.signal
      let text = compact ? signal.compactLabel->Option.getOr(signal.label) : signal.label
      if (
        index == 0 ||
          (signal.persistent == Some(true) &&
            measure(context, text) +. 18.0 <= right.contents -. left)
      ) {
        let icon = noticeIcons->Array.get(index)->Option.flatMap(icon => icon)
        right := paintBadge(context, palette, notice, icon, text, left, right.contents)
      }
    })
    let phaseWidth = right.contents -. left
    switch frame->status->Option.flatMap(status => status.phase) {
    | Some(phase) if phase != "" && phaseWidth >= 24.0 =>
      Canvas.fillStyle(context, palette.muted)
      let label =
        measure(context, phase) > phaseWidth ? ellipsize(context, phase, phaseWidth) : phase
      Canvas.text(context, label, left, 33.0)
    | _ => ()
    }
  }
}
