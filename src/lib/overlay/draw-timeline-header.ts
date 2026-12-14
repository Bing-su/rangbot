import type { DrawingContext } from "./canvas-context";
import { overlayFont, overlayNumberFont } from "./overlay-font";
import { presentation } from "./overlay-presentation";
import { numberFormat } from "./timeline-countdown";
import { nowLineHeight, pastRowHeight } from "./timeline-layout";
import type { TimelineMotion } from "./timeline-motion";
import { type Paint, ellipsize, isTransition, paintCountdown } from "./timeline-paint";
const paintHeader = (
  { context, frame, foreground, width }: Paint,
  timer: HTMLImageElement | undefined,
  clock: HTMLImageElement | undefined,
  missingPaths: string | undefined,
): void => {
  if (frame.title === undefined) {
    return;
  }
  context.font = `600 14px ${overlayFont}`;
  context.fillStyle = foreground;
  context.fillText(frame.title, 12, 19, width - 100);
  const seconds = Math.floor(((frame.elapsedMs ?? 0) + (frame.timeOffsetMs ?? 0)) / 1000),
    minutes = Math.floor(seconds / 60)
      .toString()
      .padStart(2, "0"),
    remainder = (seconds % 60).toString().padStart(2, "0");
  context.textAlign = "right";
  context.font = `600 14px ${overlayNumberFont}`;
  const elapsed = `${minutes}:${remainder}`;
  context.fillText(elapsed, width - 12, 13);
  if (timer !== undefined) {
    context.drawImage(timer, width - 31 - context.measureText(elapsed).width, 6, 14, 14);
  }
  if (clock !== undefined) {
    context.drawImage(clock, width - 26, 25, 14, 14);
  }
  context.textAlign = "left";
  if (missingPaths !== undefined) {
    context.font = `12px ${overlayFont}`;
    context.fillStyle = presentation.palettes[frame.style].muted;
    context.fillText(missingPaths, 12, 34, width - 100);
  }
};

const paintNow = (
  { context, width, frame, muted }: Paint,
  top: number,
  slots: number,
  past: TimelineMotion["past"],
): void => {
  const palette = presentation.palettes[frame.style];
  for (const [index, { label, age, opacity }] of past.entries()) {
    const y = top + (slots - index - 0.5) * pastRowHeight;
    context.globalAlpha = opacity;
    context.font = `12px ${overlayFont}`;
    context.fillStyle = muted;
    const maxWidth = width - 90;
    context.fillText(
      context.measureText(label).width > maxWidth ? ellipsize(context, label, maxWidth) : label,
      12,
      y,
    );
    const later = numberFormat(frame.language ?? "en").format(age / 1000);
    paintCountdown(context, `−${later}`, `12px ${overlayNumberFont}`, width - 12, y);
  }
  context.globalAlpha = 1;
  const y = top + slots * pastRowHeight + nowLineHeight / 2;
  const label = frame.timelineStatus?.nowLabel ?? "";
  context.font = `600 11px ${overlayFont}`;
  context.fillStyle = palette.progress;
  context.fillText(label, 12, y);
  const left = 20 + context.measureText(label).width;
  context.fillRect(left, y, Math.max(0, width - left - 12), 1);
};

const paintBadge = (
  { context: contentContext, frame }: Paint,
  notice: TimelineMotion["notices"][number],
  noticeIcon: HTMLImageElement | undefined,
  text: string,
  left: number,
  right: number,
) => {
  const palette = presentation.palettes[frame.style];
  const transition = isTransition(notice.signal.icon);
  const available = right - left - 18;
  if (available <= 0) {
    return left;
  }
  const measured = contentContext.measureText(text).width;
  const size = Math.min(available, measured);
  const x = right - size;
  if (notice.highlight > 0) {
    contentContext.globalAlpha = notice.highlight;
    contentContext.fillStyle = transition ? palette.transitionFill : palette.progressFill;
    contentContext.fillRect(x - 18, 24, size + 22, 18);
    contentContext.globalAlpha = 1;
  }
  if (noticeIcon !== undefined) {
    contentContext.drawImage(noticeIcon, x - 17, 26, 13, 13);
  }
  const accent = transition ? palette.transition : palette.progress;
  contentContext.fillStyle = transition || notice.highlight > 0 ? accent : palette.foreground;
  contentContext.fillText(
    measured <= available ? text : ellipsize(contentContext, text, size),
    x,
    33,
  );
  return x - 26;
};

const noticeWidth = (context: DrawingContext, notices: TimelineMotion["notices"]) => {
  let required = 0;
  for (const [index, { signal }] of notices.entries()) {
    if (index === 0 || signal.persistent === true) {
      required += context.measureText(signal.label).width + 26;
    }
  }
  return required;
};

const paintNotice = (
  paint: Paint,
  notices: TimelineMotion["notices"],
  noticeIcons: (HTMLImageElement | undefined)[],
  missingPaths: string | undefined,
): void => {
  const { context: contentContext, frame, width } = paint;
  const palette = presentation.palettes[frame.style];
  if (frame.title === undefined || frame.timelineOptions?.structure === false) {
    return;
  }
  contentContext.font = `600 12px ${overlayFont}`;
  const left =
    missingPaths === undefined ? 12 : 20 + contentContext.measureText(missingPaths).width;
  let right = width - 32;
  const compact = noticeWidth(contentContext, notices) > right - left + 8;
  for (const [index, notice] of notices.entries()) {
    const text = compact
      ? (notice.signal.compactLabel ?? notice.signal.label)
      : notice.signal.label;
    if (
      index > 0 &&
      (notice.signal.persistent !== true ||
        contentContext.measureText(text).width + 18 > right - left)
    ) {
      continue;
    }
    right = paintBadge(paint, notice, noticeIcons[index], text, left, right);
  }
  const phase = frame.timelineStatus?.phase;
  const phaseWidth = right - left;
  if (phase !== undefined && phase !== "" && phaseWidth >= 24) {
    contentContext.fillStyle = palette.muted;
    contentContext.fillText(
      contentContext.measureText(phase).width > phaseWidth
        ? ellipsize(contentContext, phase, phaseWidth)
        : phase,
      left,
      33,
    );
  }
};

export { paintHeader, paintNow, paintNotice };
