import type { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import { router, contentOwner as timelineOwnerId } from "$src/engine/encounter-router";
import type { TFunction, i18n } from "i18next";

import type { OverlayFrame, TimelineRow } from "./overlay-frame";
import { timelineOptionKey, timelineStatus } from "./timeline-status";

type State = ReturnType<typeof router.create>;
type Alert = Parameters<typeof alertPresentation.apply>[0][number];
type Upcoming = ReturnType<typeof router.timeline>["upcoming"][number];
type DisplayRow = ReturnType<typeof router.timeline>["display"][number];
type Role = State["session"]["role"];
type Localization = {
  uiLanguage: string;
  contentLanguage: string;
  translate: TFunction;
  numbers: Intl.NumberFormat;
  contentFor: (id: string | undefined) => i18n;
};
type OverlayAppearance = Pick<
  OverlayFrame,
  "scale" | "style" | "timelineDensity" | "timelineOptions" | "surfaceSizes" | "surfaceOpacity"
>;
type OverlayVisibility = {
  overlayTimeline: boolean;
  overlayAlerts: boolean;
};
type Options = OverlayAppearance &
  OverlayVisibility & {
    timelineAtMs?: number;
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
  ): OverlayFrame["alerts"][number] => {
    const message: OverlayFrame["alerts"][number] = {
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
    };
    return alert.countdownMs === undefined
      ? message
      : { ...message, countdownRemainingMs: alert.dueMs + alert.countdownMs - elapsedMs };
  },
  diagnosticRow = (entry: Upcoming, locale: Localization): DiagnosticRow => {
    const translated = content.translateTimeline(locale.contentFor(entry.contentId), entry.name, {
      language: locale.contentLanguage,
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
  timelineLabel = (locale: Localization, id: string, name: string) => {
    const result = content.translateTimeline(locale.contentFor(id), name, {
      language: locale.contentLanguage,
    });
    return result.kind === "translated"
      ? result.text
      : locale.translate("live.missingTranslation", { key: name });
  },
  optionLabel = (
    locale: Localization,
    id: string,
    option: Extract<DisplayRow, { kind: "choice" }>["options"][number],
  ) => {
    const name = option.name === undefined ? "" : timelineLabel(locale, id, option.name);
    if (name !== "") {
      return locale.translate(
        option.unresolved ? "overlay.timeline.namedUnresolved" : "overlay.timeline.namedOption",
        { name, lng: locale.contentLanguage },
      );
    }
    return locale.translate(
      option.unresolved ? "overlay.timeline.optionUnresolved" : "overlay.timeline.option",
      { count: option.number },
    );
  },
  eventLabel = (
    row: Pick<
      Extract<DisplayRow, { kind: "event" }>,
      "contentId" | "name" | "eventId" | "audience"
    >,
    locale: Localization,
  ) => {
    const translated = content.translateTimeline(locale.contentFor(row.contentId), row.name, {
      language: locale.contentLanguage,
    });
    const label =
      translated.kind === "translated"
        ? translated.text
        : locale.translate("live.missingTranslation", { key: row.eventId });
    return row.audience !== undefined && label !== ""
      ? `${label} · ${locale.translate(`overlay.timeline.audience.${row.audience}`, { lng: locale.contentLanguage })}`
      : label;
  },
  displayEvent = (
    row: Extract<DisplayRow, { kind: "event" }>,
    locale: Localization,
    role: Role,
  ): TimelineRow => {
    const addressed =
      row.audience !== undefined && (row.audience === "personal" || row.audience === role);
    return {
      ...row,
      id: timelineOwnerId(row.contentId, row.id),
      transitionId: timelineOwnerId(row.contentId, row.eventId),
      displayGroup:
        row.displayGroup === undefined
          ? undefined
          : timelineOwnerId(row.contentId, row.displayGroup),
      countdownLabel:
        row.timing === undefined || row.active || row.relative || row.route === "unresolved"
          ? undefined
          : locale.translate(`overlay.timeline.timer.${row.timing}`, {
              lng: locale.contentLanguage,
            }),
      importance: addressed ? "high" : row.importance,
      label: eventLabel(row, locale),
      remaining: "",
    };
  },
  displayItem = (
    row: DisplayRow,
    locale: Localization,
    role: Role,
  ): OverlayFrame["timeline"][number] => {
    if (row.kind === "event") {
      return displayEvent(row, locale, role);
    }
    if (row.kind === "choice") {
      return {
        kind: "choice",
        id: row.id,
        options: row.options
          .map((option) => ({
            id: JSON.stringify([row.id, option.id]),
            confirmationKey:
              row.selectionId === undefined
                ? undefined
                : timelineOptionKey(row.contentId, row.selectionId, option.id),
            label: optionLabel(locale, row.contentId, option),
            actions: option.actions
              .map((action) => displayEvent({ ...action, contentId: row.contentId }, locale, role))
              .filter(({ label }) => label !== ""),
            omitted: option.omitted,
          }))
          .filter(({ actions }) => actions.length > 0),
      };
    }
    if (row.kind === "loop") {
      const iteration =
        row.iteration === undefined
          ? ""
          : locale.translate(
              row.totalIterations === undefined
                ? "overlay.timeline.loopIteration"
                : "overlay.timeline.loopOfTotal",
              { count: row.iteration, total: row.totalIterations },
            );
      const label =
        row.loopPreview === true && iteration !== ""
          ? locale.translate("overlay.timeline.loopPreview", { iteration })
          : iteration;
      return { ...row, id: timelineOwnerId(row.contentId, row.id), label, remaining: "" };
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
    return {
      ...row,
      id: timelineOwnerId(row.contentId, row.id),
      label: locale.translate(key),
      remaining: "",
    };
  },
  create = (
    state: State | undefined,
    alerts: readonly Alert[],
    locale: Localization,
    options: Options,
  ): Model => {
    const translated = translateAlerts(alerts, locale);
    const projection =
      state === undefined
        ? undefined
        : router.timeline(state, {
            atMs: options.timelineAtMs,
            includeHistory: options.timelineOptions?.history !== 0,
          });
    const { upcoming = [], display = [], header } = projection ?? {};
    const translateName = (id: string, name: string) => timelineLabel(locale, id, name);
    const timeline = upcoming
      .map((entry) => diagnosticRow(entry, locale))
      .filter(({ label }) => label !== "");
    const rows = display
      .map((row) => displayItem(row, locale, state?.session.role))
      .filter((item) => (item.kind === "choice" ? item.options.length > 0 : item.label !== ""));
    // Presentation has no timers or host calls; visibility changes only the game frame, not diagnostics.
    return {
      alerts: translated,
      timeline,
      frame: {
        title: header === undefined ? undefined : translateName(header.id, header.name),
        elapsedMs: header?.elapsedMs,
        ...timelineStatus(
          projection,
          locale.translate,
          translateName,
          locale.contentLanguage,
          (item) => eventLabel(item, locale),
        ),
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
        timelineOptions: options.timelineOptions,
        surfaceSizes: options.surfaceSizes,
        surfaceOpacity: options.surfaceOpacity,
        timelineVisible: options.overlayTimeline,
      },
    };
  },
  overlayModel = { create };

export { overlayModel };
export type { OverlayAppearance, OverlayVisibility };
