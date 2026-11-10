import type { diagnostics } from "$src/diagnostics";
import { hostClient } from "$src/host/host-client";
import type { PositionStatus } from "$src/host/host-client";
import { overlayScale as scaleDefinition } from "$src/lib/overlay/overlay-scale";
import { surfaceOpacity } from "$src/lib/overlay/surface-opacity";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import { type ContentOption, optionStorageKey, optionValue } from "$src/settings/content-options";
import { settings } from "$src/settings/settings";
import type { Settings as SavedSettings } from "$src/settings/settings";
import { settingsStore } from "$src/settings/settings-store";
import { z } from "zod";

type SampleStatus = "idle" | "requested" | "unavailable" | "failed";
const setupStepSchema = z.enum(["preview", "position", "audio", "done"]);
type SetupStep = z.infer<typeof setupStepSchema>;
interface SettingsState extends Omit<
  SavedSettings,
  | "version"
  | "overlayPosition"
  | "alertsPosition"
  | "surfaceOpacity"
  | "uiLanguage"
  | "contentLanguage"
> {
  uiLanguage: SavedSettings["uiLanguage"] | undefined;
  contentLanguage: SavedSettings["contentLanguage"] | undefined;
  settingsTab: string;
  setupStep: SetupStep;
  settingsPreviewBusy: boolean;
  overlaySample: SampleStatus;
  speechSample: SampleStatus;
  soundSample: SampleStatus;
  setupPositionConfirmed: boolean;
  setupStorageFailed: boolean;
  setupWritable: boolean;
  overlayFailed: boolean;
  overlayScaleFailed: boolean;
  surfacePositioning: Record<"timeline" | "alerts", boolean>;
  surfacePreviewUntil: number;
  surfacePreviewTarget: "timeline" | "alerts";
  selectedSurface: "timeline" | "alerts";
  positionRestoreFailed: Record<"timeline" | "alerts", boolean>;
  surfacePositions: Record<"timeline" | "alerts", SavedSettings["overlayPosition"]>;
  opacitySettings: SavedSettings["surfaceOpacity"];
  sizeBeforePositioning: SavedSettings["surfaceSizes"];
  sizeFailed: boolean;
  settingsFailed: boolean;
  settingsApplyFailed: boolean;
  settingsWritable: boolean;
}
const setupStorageKey = "rangbot.act.setup";
interface Options {
  diagnostic: (kind: ReturnType<typeof diagnostics.append>[number]["kind"]) => void;
  languages: () => { uiLanguage: string; contentLanguage: string };
  hasHost: () => boolean;
  hasInput: () => boolean;
  setContext: (context: unknown) => void;
}

const getStorage = () => globalThis.localStorage;

// Keep persisted preferences and cancellable geometry together; saving must not commit an unfinished drag.
const create = (options: Options) => {
  const state = $state<SettingsState>({
    settingsTab: "overlay",
    setupStep: "preview",
    settingsPreviewBusy: false,
    overlaySample: "idle",
    speechSample: "idle",
    soundSample: "idle",
    setupPositionConfirmed: false,
    setupStorageFailed: false,
    setupWritable: false,
    overlayFailed: false,
    overlayAlerts: true,
    overlayScale: scaleDefinition.defaultValue,
    overlayScaleFailed: false,
    overlayStyle: "light",
    overlayTimeline: true,
    timelineDensity: "comfortable",
    surfacePositioning: { timeline: false, alerts: false },
    surfacePreviewUntil: 0,
    surfacePreviewTarget: "timeline",
    selectedSurface: "timeline",
    positionRestoreFailed: { timeline: false, alerts: false },
    surfacePositions: {
      timeline: undefined,
      alerts: undefined,
    },
    surfaceSizes: structuredClone(surfaceSize.defaults),
    opacitySettings: structuredClone(surfaceOpacity.defaults),
    sizeBeforePositioning: structuredClone(surfaceSize.defaults),
    sizeFailed: false,
    settingsFailed: false,
    settingsApplyFailed: false,
    soundEnabled: true,
    speechEnabled: true,
    uiLanguage: undefined as SavedSettings["uiLanguage"] | undefined,
    contentLanguage: undefined as SavedSettings["contentLanguage"] | undefined,
    logLanguage: "unknown",
    triggerOptions: {},
    settingsWritable: false,
  });

  const failSettings = () => {
    if (!state.settingsFailed) {
      options.diagnostic("settingsError");
    }
    state.settingsFailed = true;
  };

  const loadSettings = () => {
    const result = settingsStore.load(getStorage);
    if (result.kind !== "loaded" && result.kind !== "missing") {
      failSettings();
      return;
    }
    if (result.kind === "loaded") {
      ({
        uiLanguage: state.uiLanguage,
        contentLanguage: state.contentLanguage,
        logLanguage: state.logLanguage,
        overlayAlerts: state.overlayAlerts,
        overlayScale: state.overlayScale,
        overlayStyle: state.overlayStyle,
        soundEnabled: state.soundEnabled,
        speechEnabled: state.speechEnabled,
        overlayTimeline: state.overlayTimeline,
        timelineDensity: state.timelineDensity,
        triggerOptions: state.triggerOptions,
      } = result.value);
      state.surfacePositions.timeline = result.value.overlayPosition;
      state.surfacePositions.alerts = result.value.alertsPosition;
      state.surfaceSizes = structuredClone(result.value.surfaceSizes);
      state.opacitySettings = structuredClone(result.value.surfaceOpacity);
    }
    state.settingsWritable = true;
  };

  const advanceSetup = (step: SetupStep) => {
    state.setupStep = step;
    if (!state.setupWritable) {
      return;
    }
    try {
      globalThis.localStorage.setItem(setupStorageKey, step);
      state.setupStorageFailed = false;
    } catch {
      state.setupStorageFailed = true;
    }
  };

  const saveSettings = (candidateOptions = state.triggerOptions) => {
    const value = {
      contentLanguage: state.contentLanguage ?? options.languages().contentLanguage,
      logLanguage: state.logLanguage,
      overlayAlerts: state.overlayAlerts,
      overlayScale: state.overlayScale,
      overlayStyle: state.overlayStyle,
      overlayTimeline: state.overlayTimeline,
      soundEnabled: state.soundEnabled,
      speechEnabled: state.speechEnabled,
      timelineDensity: state.timelineDensity,
      triggerOptions: candidateOptions,
      uiLanguage: state.uiLanguage ?? options.languages().uiLanguage,
      version: settings.version,
      // Finish commits geometry; changing opacity must not save a drag that can still be cancelled.
      surfaceSizes: {
        timeline: state.surfacePositioning.timeline
          ? state.sizeBeforePositioning.timeline
          : state.surfaceSizes.timeline,
        alerts: state.surfacePositioning.alerts
          ? state.sizeBeforePositioning.alerts
          : state.surfaceSizes.alerts,
      },
      surfaceOpacity: state.opacitySettings,
      overlayPosition: state.surfacePositions.timeline,
      alertsPosition: state.surfacePositions.alerts,
    };
    if (!state.settingsWritable || !settingsStore.save(getStorage, value)) {
      failSettings();
      return false;
    }
    state.settingsFailed = false;
    return true;
  };

  const applyContext = () => {
    try {
      options.setContext({ logLanguage: state.logLanguage, options: state.triggerOptions });
      state.settingsApplyFailed = false;
      return true;
    } catch {
      // Keep saved repairs so the remaining invalid choices can be corrected one at a time.
      state.settingsApplyFailed = true;
      return false;
    }
  };

  const selectContentOption = (encounterId: string, option: ContentOption, value: string) => {
    const unavailable =
      option.unavailableReasonKey !== undefined ||
      (option.kind === "select" &&
        option.choices.some(
          (choice) => choice.value === value && choice.unavailableReasonKey !== undefined,
        ));
    if (unavailable) {
      return false;
    }
    let candidate: Record<string, string>;
    try {
      candidate = {
        ...state.triggerOptions,
        [optionStorageKey(encounterId, option.id)]: optionValue(option, value),
      };
    } catch {
      failSettings();
      return false;
    }
    if (!saveSettings(candidate)) {
      return false;
    }
    state.triggerOptions = candidate;
    return applyContext();
  };

  const finishSetupPosition = () => {
    advanceSetup("audio");
    state.settingsTab = "audio";
  };

  const selectLogLanguage = (language: "en" | "ko" | "unknown") => {
    if (language === state.logLanguage) {
      return;
    }
    state.logLanguage = language;
    saveSettings();
    applyContext();
  };

  const selectOverlayScale = (scale: (typeof scaleDefinition.values)[number]) => {
    state.overlayScale = scale;
    saveSettings();
    if (options.hasInput() && !hostClient.setScale(scale)) {
      state.overlayScaleFailed = true;
      options.diagnostic("overlayError");
    }
  };

  const failOverlay = () => {
    if (!state.overlayFailed) {
      options.diagnostic("overlayError");
    }
    state.overlayFailed = true;
  };

  const resizeSurface = (dimension: "width" | "height", value: number) => {
    const result = surfaceSize.schema.safeParse({
      ...state.surfaceSizes[state.selectedSurface],
      [dimension]: value,
    });
    state.sizeFailed = !result.success;
    if (!result.success) {
      return;
    }
    state.surfaceSizes[state.selectedSurface] = result.data;
    saveSettings();
    const position = state.surfacePositions[state.selectedSurface] ?? {
      left: state.selectedSurface === "timeline" ? 30 : 430,
      top: 30,
    };
    if (
      options.hasHost() &&
      !hostClient.restorePosition(position, state.selectedSurface, result.data)
    ) {
      failOverlay();
    }
  };

  const resetSurfaceGeometry = () => {
    state.surfaceSizes[state.selectedSurface] = { ...surfaceSize.defaults[state.selectedSurface] };
    const position = { left: 30, top: 30 };
    state.surfacePositions[state.selectedSurface] = position;
    saveSettings();
    if (
      options.hasHost() &&
      !hostClient.restorePosition(
        position,
        state.selectedSurface,
        state.surfaceSizes[state.selectedSurface],
      )
    ) {
      failOverlay();
    }
  };

  const toggleSurfacePositioning = () => {
    const enabled = state.surfacePositioning[state.selectedSurface];
    if (!enabled) {
      const position = state.surfacePositions[state.selectedSurface] ?? {
        left: state.selectedSurface === "timeline" ? 30 : 430,
        top: 30,
      };
      if (
        !hostClient.restorePosition(
          position,
          state.selectedSurface,
          state.surfaceSizes[state.selectedSurface],
        )
      ) {
        failOverlay();
        return;
      }
    }
    if (!hostClient.setPositioning(enabled ? "off" : "on", state.selectedSurface)) {
      failOverlay();
    }
  };

  const cancelSurfacePositioning = () => {
    state.surfaceSizes[state.selectedSurface] = {
      ...state.sizeBeforePositioning[state.selectedSurface],
    };
    if (!hostClient.setPositioning("cancel", state.selectedSurface)) {
      failOverlay();
    }
  };

  const receivePosition = (
    surface: "timeline" | "alerts",
    { enabled, position, size }: PositionStatus,
  ) => {
    if (enabled && !state.surfacePositioning[surface]) {
      state.sizeBeforePositioning[surface] = { ...state.surfaceSizes[surface] };
    }
    if (size !== undefined) {
      state.surfaceSizes[surface] = size;
    }
    state.surfacePositioning[surface] = enabled;
    if (!enabled && position !== undefined) {
      state.surfacePositions[surface] = position;
      state.positionRestoreFailed[surface] = false;
      const saved = saveSettings();
      if (surface === "timeline") {
        state.setupPositionConfirmed = saved;
        if (saved && state.setupStep === "position") {
          finishSetupPosition();
        }
      }
    }
  };
  const load = () => {
    loadSettings();
    try {
      const saved = globalThis.localStorage.getItem(setupStorageKey);
      const parsed = setupStepSchema.safeParse(saved ?? "preview");
      if (parsed.success) {
        state.setupWritable = true;
        state.setupStep =
          (parsed.data === "audio" || parsed.data === "done") &&
          state.surfacePositions.timeline === undefined
            ? "position"
            : parsed.data;
        if (state.setupStep === "audio") {
          state.settingsTab = "audio";
        }
      } else {
        state.setupStorageFailed = true;
      }
    } catch {
      state.setupStorageFailed = true;
    }
  };
  const restoreOverlays = () => {
    if (!hostClient.setScale(state.overlayScale)) {
      state.overlayScaleFailed = true;
      options.diagnostic("overlayError");
    }
    for (const [surface, position] of [
      ["timeline", state.surfacePositions.timeline],
      ["alerts", state.surfacePositions.alerts],
    ] as const) {
      if (
        position !== undefined &&
        !hostClient.restorePosition(position, surface, state.surfaceSizes[surface])
      ) {
        state.positionRestoreFailed[surface] = true;
        options.diagnostic("overlayError");
      }
    }
  };
  return {
    state,
    load,
    restoreOverlays,
    advanceSetup,
    saveSettings,
    finishSetupPosition,
    selectLogLanguage,
    selectContentOption,
    selectOverlayScale,
    failOverlay,
    resizeSurface,
    resetSurfaceGeometry,
    toggleSurfacePositioning,
    cancelSurfacePositioning,
    receivePosition,
  };
};
const settingsController = { create };
export { settingsController };
export type { SampleStatus };
