import type { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import { router } from "$src/engine/encounter-router";
import type { TFunction, i18n } from "i18next";

import type { OverlayFrame, TimelineRow } from "./overlay-frame";

type State = ReturnType<typeof router.create>;
type Alert = Parameters<typeof alertPresentation.apply>[0][number];
type Upcoming = ReturnType<typeof router.upcoming>[number];
type DisplayRow = ReturnType<typeof router.display>[number];
type Localization = {
  uiLanguage: string;
  contentLanguage: string;
  translate: TFunction;
  numbers: Intl.NumberFormat;
  contentFor: (id: string | undefined) => i18n;
};
type Options = Pick<
  OverlayFrame,
  "scale" | "style" | "timelineDensity" | "surfaceSizes" | "surfaceOpacity"
> & {
  overlayTimeline: boolean;
  overlayAlerts: boolean;
  alertDurationMs: number;
};
type TranslatedAlert = { alert: Alert; translation: ReturnType<typeof content.translate> };
type DiagnosticRow = {
  label: string;
  lang: string;
  progress: number | undefined;
  remaining: string;
  remainingMs: number;
};
type Model = { alerts: TranslatedAlert[]; timeline: DiagnosticRow[]; frame: OverlayFrame };

const mechanicIcons: ReadonlyMap<
  string,
  NonNullable<OverlayFrame["alerts"][number]["icon"]>
> = new Map([
  ["global.aoe", "mechanic.raidwide"],
  ["global.bigAoe", "mechanic.raidwide"],
  ["global.spread", "mechanic.spread"],
  ["global.stack", "mechanic.stack"],
  ["global.stackOnYou", "mechanic.stack"],
  ["global.stackOnPlayer", "mechanic.stack"],
  ["global.tankBuster", "mechanic.tankbuster"],
  ["global.tankBusterOnYou", "mechanic.tankbuster"],
  ["global.tankBusterOnPlayer", "mechanic.tankbuster"],
  ["global.sharedTankBuster", "mechanic.tankbuster"],
  ["global.sharedTankBusterOnYou", "mechanic.tankbuster"],
  ["global.sharedTankBusterOnPlayer", "mechanic.tankbuster"],
]);

const translateAlerts = (alerts: readonly Alert[], locale: Localization): TranslatedAlert[] =>
    alerts.map((alert) => ({
      alert,
      translation: content.translate(locale.contentFor(alert.contentId), alert.messageKey, {
        language: locale.contentLanguage,
        values: alert.values,
      }),
    })),
  alertMessage = (
    { alert, translation }: TranslatedAlert,
    elapsedMs: number,
    durationMs: number,
    locale: Localization,
  ): OverlayFrame["alerts"][number] => ({
    // Countdown alerts keep their distinct timing even when the action has the same text.
    actionKey:
      alert.countdownMs === undefined
        ? JSON.stringify([alert.contentId, alert.messageKey, alert.values])
        : undefined,
    issuedAtMs: alert.dueMs,
    instruction: alert.instruction,
    icon: alert.icon ?? mechanicIcons.get(alert.messageKey),
    severity: alert.severity,
    text:
      translation.kind === "translated"
        ? translation.text
        : locale.translate("live.missingTranslation", { key: alert.messageKey }),
    remainingMs: alert.dueMs + (alert.durationMs ?? durationMs) - elapsedMs,
    ...(alert.countdownMs === undefined
      ? {}
      : { countdownRemainingMs: alert.dueMs + alert.countdownMs - elapsedMs }),
  }),
  diagnosticRow = (entry: Upcoming, locale: Localization): DiagnosticRow => {
    const translated = content.translateTimeline(locale.contentFor(entry.contentId), entry.name, {
      language: locale.contentLanguage,
      values: entry.values,
    });
    let label = locale.translate("live.missingTranslation", { key: entry.id }),
      lang = locale.uiLanguage;
    if (translated.kind === "translated") {
      label = translated.text;
      lang = translated.language;
    }
    return {
      label,
      lang,
      progress: entry.progress,
      remaining: locale.numbers.format(Math.ceil(entry.remainingMs / 1000)),
      remainingMs: entry.remainingMs,
    };
  },
  displayEvent = (
    row: Extract<DisplayRow, { kind: "event" }>,
    locale: Localization,
  ): TimelineRow => {
    const translated = content.translateTimeline(locale.contentFor(row.contentId), row.name, {
      language: locale.contentLanguage,
      values: row.values,
    });
    const label =
      translated.kind === "translated"
        ? translated.text
        : locale.translate("live.missingTranslation", { key: row.eventId });
    return { ...row, label, remaining: "" };
  },
  displayItem = (row: DisplayRow, locale: Localization): OverlayFrame["timeline"][number] => {
    if (row.kind === "event") {
      return displayEvent(row, locale);
    }
    if (row.kind === "choice") {
      return {
        kind: "choice",
        id: row.id,
        options: row.options
          .map((option, index) => ({
            label: locale.translate(
              option.unresolved ? "overlay.timeline.optionUnresolved" : "overlay.timeline.option",
              { count: index + 1 },
            ),
            actions: option.actions
              .map((action) => displayEvent({ ...action, contentId: row.contentId }, locale))
              .filter(({ label }) => label !== ""),
            omitted: option.omitted,
          }))
          .filter(({ actions }) => actions.length > 0),
      };
    }
    if (row.kind === "loop") {
      const label = row.iteration === undefined ? "" : `×${locale.numbers.format(row.iteration)}`;
      return { ...row, label, remaining: "" };
    }
    const key =
      row.kind === "merge" && row.relative === false
        ? "overlay.timeline.mergePoint"
        : {
            merge: "overlay.timeline.merge",
            truncated: "overlay.timeline.truncated",
            error: "overlay.timeline.error",
            waiting: "overlay.timeline.waiting",
          }[row.kind];
    return { ...row, label: locale.translate(key), remaining: "" };
  },
  header = (
    state: State | undefined,
    locale: Localization,
  ): Pick<OverlayFrame, "title" | "elapsedMs"> => {
    const owner = state?.sessions.find((entry) => entry.session.structured?.frame.running === true),
      frame = owner?.session.structured?.frame;
    if (frame === undefined) {
      return {};
    }
    return {
      title: content.translateTimeline(locale.contentFor(owner?.id), frame.document.name, {
        language: locale.contentLanguage,
      }).text,
      elapsedMs:
        frame.atMs - (frame.clocks.find((clock) => clock.id === "fight")?.originMs ?? frame.atMs),
    };
  },
  create = (
    state: State | undefined,
    alerts: readonly Alert[],
    locale: Localization,
    options: Options,
  ): Model => {
    const translated = translateAlerts(alerts, locale),
      timeline =
        state === undefined
          ? []
          : router
              .upcoming(state)
              .map((entry) => diagnosticRow(entry, locale))
              .filter(({ label }) => label !== ""),
      rows =
        state === undefined
          ? []
          : router
              .display(state)
              .map((row) => displayItem(row, locale))
              .filter((item) =>
                item.kind === "choice" ? item.options.length > 0 : item.label !== "",
              );
    // Presentation has no timers or host calls; visibility changes only the game frame, not diagnostics.
    return {
      alerts: translated,
      timeline,
      frame: {
        ...header(state, locale),
        alerts: options.overlayAlerts
          ? translated.map((alert) =>
              alertMessage(alert, state?.session.elapsedMs ?? 0, options.alertDurationMs, locale),
            )
          : [],
        timeline: options.overlayTimeline ? rows : [],
        language: locale.uiLanguage,
        scale: options.scale,
        style: options.style,
        timelineDensity: options.timelineDensity,
        surfaceSizes: options.surfaceSizes,
        surfaceOpacity: options.surfaceOpacity,
        timelineVisible: options.overlayTimeline,
      },
    };
  },
  overlayModel = { create };

export { overlayModel };
