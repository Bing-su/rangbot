import type { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import { router } from "$src/engine/encounter-router";
import type { TFunction, i18n } from "i18next";

import type { OverlayFrame } from "./overlay-frame";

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
    instruction: alert.instruction,
    icon: alert.icon,
    severity: alert.severity,
    text:
      translation.kind === "translated"
        ? translation.text
        : locale.translate("app.missingTranslation", { key: alert.messageKey }),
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
    let label = locale.translate("app.missingTranslation", { key: entry.id }),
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
  displayRow = (row: DisplayRow, locale: Localization): OverlayFrame["timeline"][number] => {
    if (row.kind !== "event") {
      const key =
        row.kind === "merge" && row.relative === false
          ? "app.branchMerge"
          : {
              choice: "app.timelineChoice",
              merge: "app.timelineMerge",
              loop: "app.timelineLoop",
              truncated: "app.timelineTruncated",
              error: "app.timelineError",
              waiting: "app.timelineWaiting",
            }[row.kind];
      return {
        ...row,
        kind: row.kind,
        label:
          row.optionIndex === undefined
            ? locale.translate(key, { count: row.iteration })
            : locale.translate(
                row.unresolved === true ? "app.timelineOptionUnresolved" : "app.timelineOption",
                { count: row.optionIndex },
              ),
        remaining: "",
      };
    }
    const translated = content.translateTimeline(locale.contentFor(row.contentId), row.name, {
      language: locale.contentLanguage,
      values: row.values,
    });
    const label =
      translated.kind === "translated"
        ? translated.text
        : locale.translate("app.missingTranslation", { key: row.eventId });
    return Object.assign({}, row, {
      label,
      remaining: "",
    });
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
              .map((row) => displayRow(row, locale))
              .filter(({ label }) => label !== "");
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
        northLabel: locale.translate("app.north"),
        overflowLabel: (additional) => locale.translate("app.moreAlerts", { additional }),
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
