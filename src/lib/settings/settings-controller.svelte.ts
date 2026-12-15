import type { diagnostics } from "$src/diagnostics";
import type { SessionContextInput } from "$src/engine/session/session-schema";
import { type PositionStatus, hostClient } from "$src/host/host-client";
import { surfaceSize } from "$src/lib/overlay/surface-size";
import type { Surface } from "$src/lib/overlay/surface-stream";
import { alertOutput } from "$src/settings/alert-output";
import { type ContentOption, optionStorageKey, optionValue } from "$src/settings/content-options";
import { type PluginLanguage, languagePreferences } from "$src/settings/language-preferences";
import { settings } from "$src/settings/settings";
import type { Settings as SavedSettings } from "$src/settings/settings";
import { settingsStore } from "$src/settings/settings-store";

type PositionAction = Parameters<typeof hostClient.setPositioning>[0];
type SampleStatus = "idle" | "unavailable";
interface SettingsState extends Omit<
  SavedSettings,
  "version" | "overlayPosition" | "alertsPosition" | "surfaceOpacity"
> {
  overlaySample: SampleStatus;
  overlayFailed: boolean;
  overlayScaleFailed: boolean;
  surfacePositioning: Record<Surface, boolean>;
  positioningPending: { surface: Surface; action: PositionAction } | undefined;
  surfacePreviewUntil: number;
  surfacePreviewTarget: Surface;
  selectedSurface: Surface;
  positionRestoreFailed: Record<Surface, boolean>;
  surfacePositions: Record<Surface, SavedSettings["overlayPosition"]>;
  opacitySettings: SavedSettings["surfaceOpacity"];
  sizeBeforePositioning: SavedSettings["surfaceSizes"];
  sizeFailed: boolean;
  settingsFailed: boolean;
  settingsApplyFailed: boolean;
  settingsWritable: boolean;
}
const defaultPositions = {
  timeline: { left: 30, top: 30 },
  alerts: { left: 430, top: 30 },
} as const;
interface Options {
  diagnostic: (kind: ReturnType<typeof diagnostics.append>[number]["kind"]) => void;
  detectedLogLanguage?: () => PluginLanguage | undefined;
  hasHost: () => boolean;
  hasInput: () => boolean;
  setContext: (context: SessionContextInput) => void;
}

const getStorage = () => globalThis.localStorage;

function editableSettings(value: SavedSettings) {
  const {
    version: _version,
    alertsPosition,
    overlayPosition,
    surfaceOpacity,
    ...preferences
  } = structuredClone(value);
  return {
    ...preferences,
    surfacePositions: { timeline: overlayPosition, alerts: alertsPosition },
    opacitySettings: surfaceOpacity,
  };
}

function createOverlayControls(
  state: SettingsState,
  options: Pick<Options, "hasHost" | "hasInput" | "diagnostic">,
  saveSettings: () => boolean,
) {
  const receiveScale = (ok: boolean) => {
    state.overlayScaleFailed = !ok;
    if (!ok) {
      options.diagnostic("overlayError");
    }
  };

  const selectOverlayScale = (scale: SavedSettings["overlayScale"]) => {
    state.overlayScale = scale;
    saveSettings();
    if (options.hasInput() && !hostClient.setScale(scale)) {
      receiveScale(false);
    }
  };

  const failOverlay = () => {
    if (!state.overlayFailed) {
      options.diagnostic("overlayError");
    }
    state.overlayFailed = true;
  };

  const stopSurfacePreview = () => {
    if (
      state.surfacePreviewUntil > performance.now() &&
      hostClient.clearOverlays(state.surfacePreviewTarget) !== true
    ) {
      failOverlay();
    }
    state.surfacePreviewUntil = 0;
    state.overlaySample = "idle";
  };

  const receivePositionRestore = (surface: Surface, ok: boolean) => {
    state.positionRestoreFailed[surface] = !ok;
    if (!ok) {
      options.diagnostic("overlayError");
    }
  };
  const restoreSurface = (surface: Surface) => {
    const position = state.surfacePositions[surface] ?? defaultPositions[surface];
    if (!hostClient.restorePosition(position, surface, state.surfaceSizes[surface])) {
      receivePositionRestore(surface, false);
      return false;
    }
    return true;
  };

  const saveGeometry = (surface: Surface, size: SavedSettings["surfaceSizes"][Surface]) => {
    state.sizeFailed = false;
    state.surfaceSizes[surface] = size;
    saveSettings();
    if (options.hasHost()) {
      restoreSurface(surface);
    }
  };
  const resizeSurface = (dimension: "width" | "height", value: number) => {
    const surface = state.selectedSurface;
    const result = surfaceSize.schema.safeParse({
      ...state.surfaceSizes[surface],
      [dimension]: value,
    });
    if (!result.success) {
      state.sizeFailed = true;
      return false;
    }
    saveGeometry(surface, result.data);
    return true;
  };

  const resetSurfaceGeometry = () => {
    const surface = state.selectedSurface;
    state.surfacePositions[surface] = { ...defaultPositions[surface] };
    saveGeometry(surface, { ...surfaceSize.defaults[surface] });
  };

  const setOpacity = (layer: "background" | "content", value: number) => {
    const surface = state.selectedSurface;
    state.opacitySettings[surface] = { ...state.opacitySettings[surface], [layer]: value };
    saveSettings();
  };

  const requestPositioning = (surface: Surface, action: PositionAction) => {
    const previous = state.positioningPending;
    state.positioningPending = { surface, action };
    if (!hostClient.setPositioning(action, surface)) {
      state.positioningPending = previous;
      failOverlay();
    }
  };

  const toggleSurfacePositioning = () => {
    const surface = state.selectedSurface;
    if (state.surfacePositioning[surface]) {
      requestPositioning(surface, "off");
      return;
    }
    stopSurfacePreview();
    state.sizeFailed = false;
    if (restoreSurface(surface)) {
      requestPositioning(surface, "on");
    }
  };

  const cancelSurfacePositioning = () => {
    const surface = state.selectedSurface;
    const pending = state.positioningPending;
    if (pending ? pending.action === "on" : state.surfacePositioning[surface]) {
      requestPositioning(surface, "cancel");
    }
  };

  const receivePosition = (surface: Surface, { enabled, position, size }: PositionStatus) => {
    // An earlier start or resize can arrive while the host is finishing or cancelling the edit.
    const pending = state.positioningPending;
    if (pending?.surface === surface && (!enabled || pending.action === "on")) {
      state.positioningPending = undefined;
    }
    if (enabled && !state.surfacePositioning[surface]) {
      state.sizeBeforePositioning[surface] = { ...state.surfaceSizes[surface] };
    }
    if (!enabled && position === undefined && state.surfacePositioning[surface]) {
      state.surfaceSizes[surface] = { ...state.sizeBeforePositioning[surface] };
    }
    if (size !== undefined) {
      state.surfaceSizes[surface] = size;
    }
    state.surfacePositioning[surface] = enabled;
    if (!enabled && position !== undefined) {
      state.surfacePositions[surface] = position;
      state.positionRestoreFailed[surface] = false;
      saveSettings();
    }
  };
  const restoreOverlays = () => {
    if (!hostClient.setScale(state.overlayScale)) {
      receiveScale(false);
    }
    for (const surface of ["timeline", "alerts"] as const) {
      if (state.surfacePositions[surface] !== undefined) {
        restoreSurface(surface);
      }
    }
  };
  const receivePreview = (surface: Surface, ok: boolean) => {
    if (surface !== state.surfacePreviewTarget || state.surfacePreviewUntil <= 0) {
      return;
    }
    state.overlaySample = ok ? "idle" : "unavailable";
    if (!ok) {
      state.surfacePreviewUntil = 0;
    }
  };
  const listenOverlays = () => {
    const unsubscribe = [
      hostClient.listenOverlay((ok) => {
        if (ok) {
          state.overlayFailed = false;
        } else {
          failOverlay();
        }
      }),
      hostClient.listenPosition(receivePosition),
      hostClient.listenPositionRestore(receivePositionRestore),
      hostClient.listenSurfacePreview(receivePreview),
      hostClient.listenScale(receiveScale),
    ];
    return () => {
      for (const stop of unsubscribe) {
        stop();
      }
    };
  };

  return {
    listenOverlays,
    setOpacity,
    restoreOverlays,
    selectOverlayScale,
    failOverlay,
    stopSurfacePreview,
    previewOverlay: () => {
      state.surfacePreviewTarget = state.selectedSurface;
      state.overlaySample = "idle";
      state.surfacePreviewUntil = performance.now() + 4000;
      if (!hostClient.previewSurface(state.selectedSurface)) {
        receivePreview(state.selectedSurface, false);
      }
    },

    selectSurface: (surface: Surface) => {
      if (surface !== state.selectedSurface) {
        stopSurfacePreview();
        state.sizeFailed = false;
        state.selectedSurface = surface;
      }
    },
    leaveOverlay: () => {
      stopSurfacePreview();
      cancelSurfacePositioning();
      state.sizeFailed = false;
    },
    resizeSurface,
    resetSurfaceGeometry,
    toggleSurfacePositioning,
    cancelSurfacePositioning,
    receivePosition,
  };
}

// Keep persisted preferences and cancellable geometry together; saving must not commit an unfinished drag.
const create = (options: Options) => {
  const state = $state<SettingsState>({
    ...editableSettings(settings.defaults),
    overlaySample: "idle",
    overlayFailed: false,
    overlayScaleFailed: false,
    surfacePositioning: { timeline: false, alerts: false },
    positioningPending: undefined,
    surfacePreviewUntil: 0,
    surfacePreviewTarget: "timeline",
    selectedSurface: "timeline",
    positionRestoreFailed: { timeline: false, alerts: false },
    sizeBeforePositioning: structuredClone(settings.defaults.surfaceSizes),
    sizeFailed: false,
    settingsFailed: false,
    settingsApplyFailed: false,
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
      Object.assign(state, editableSettings(result.value));
    }
    state.settingsWritable = true;
  };

  const saveSettings = (candidateOptions = state.triggerOptions) => {
    const value = {
      alertOutput: state.alertOutput,
      contentLanguage: state.contentLanguage,
      logLanguage: state.logLanguage,
      overlayAlerts: state.overlayAlerts,
      overlayScale: state.overlayScale,
      overlayStyle: state.overlayStyle,
      overlayTimeline: state.overlayTimeline,
      soundEnabled: state.soundEnabled,
      speechEnabled: state.speechEnabled,
      timelineDensity: state.timelineDensity,
      timelineOptions: state.timelineOptions,
      triggerOptions: candidateOptions,
      uiLanguage: state.uiLanguage,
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

  const context = (): SessionContextInput => ({
    logLanguage: languagePreferences.resolveLogLanguage(
      state.logLanguage,
      options.detectedLogLanguage?.(),
    ),
    options: state.triggerOptions,
  });
  const applyContext = () => {
    try {
      options.setContext(context());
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
    let encoded: string;
    try {
      encoded = optionValue(option, value);
    } catch {
      failSettings();
      return false;
    }
    const candidate = {
      ...state.triggerOptions,
      [optionStorageKey(encounterId, option.id)]: encoded,
    };
    if (!saveSettings(candidate)) {
      return false;
    }
    state.triggerOptions = candidate;
    return applyContext();
  };

  const selectLogLanguage = (language: SavedSettings["logLanguage"]) => {
    if (language === state.logLanguage) {
      return;
    }
    state.logLanguage = language;
    saveSettings();
    applyContext();
  };

  const appearance = $derived({
    scale: state.overlayScale,
    style: state.overlayStyle,
    timelineDensity: state.timelineDensity,
    timelineOptions: state.timelineOptions,
    surfaceSizes: state.surfaceSizes,
    surfaceOpacity: state.opacitySettings,
  });
  const visibility = $derived({
    overlayTimeline: state.overlayTimeline,
    overlayAlerts: state.overlayAlerts && alertOutput.includesText(state.alertOutput),
  });
  return {
    state,
    get appearance() {
      return appearance;
    },
    get visibility() {
      return visibility;
    },
    get audioEnabled() {
      return alertOutput.includesSound(state.alertOutput);
    },
    load: loadSettings,
    saveSettings,
    context,
    selectLogLanguage,
    selectContentOption,
    ...createOverlayControls(state, options, saveSettings),
  };
};

const settingsController = { create };
export { settingsController };
export type SettingsController = ReturnType<typeof create>;
