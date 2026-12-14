import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { router } from "$src/engine/encounter-router";
import { createI18n } from "$src/i18n";
import { drawOverlay } from "$src/lib/overlay/draw-overlay";
import { overlayModel } from "$src/lib/overlay/overlay-model";
import { surfaceOpacity } from "$src/lib/overlay/surface-opacity";

const parameters = new URLSearchParams(location.search);
const width = Number(parameters.get("width") ?? 320);
const encounter = registry.find(({ id }) => id === "dt-raid-r12s");
if (encounter === undefined) {
  throw new Error("Missing R12S registration");
}

const sourceId = "r12s-canvas";
const entered = router.step(
  router.create(
    [{ id: encounter.id, zoneIds: encounter.zoneIds, encounter: encounter.encounter }],
    sourceId,
  ),
  {
    kind: "zoneSnapshot",
    sourceId,
    sequence: 1,
    elapsedMs: 0,
    zoneId: "52F",
  },
).state;
const combat = (state: typeof entered, sequence: number, inGameCombat: boolean) =>
  router.step(state, {
    kind: "overlayEvent",
    sourceId,
    sequence,
    elapsedMs: 0,
    imported: false,
    payload: JSON.stringify({ type: "InCombat", inACTCombat: inGameCombat, inGameCombat }),
  }).state;
const started = combat(combat(entered, 2, false), 3, true);
let state = router.step(started, {
  kind: "tick",
  sourceId,
  sequence: 4,
  elapsedMs: 340000,
}).state;
if (parameters.has("selected")) {
  state = router.step(state, {
    kind: "log",
    sourceId,
    sequence: 5,
    elapsedMs: 342600,
    imported: false,
    line: "[12:00:00.000] ActionEffect 15:40000001:Lindwurm:B4CB:Serpentine Scourge:40000001:Lindwurm:722003:858E0000:1B:B4CB8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:002118CF:0:1:00::01:B4CB:B4CB:0.600:8D5A",
  }).state;
}
const [ui, catalog] = await Promise.all([
  createI18n("en"),
  content.createI18n("en", encounter.catalogs),
]);
const { frame } = overlayModel.create(
  state,
  [],
  {
    uiLanguage: "en",
    contentLanguage: "en",
    translate: ui.getFixedT("en"),
    numbers: new Intl.NumberFormat("en"),
    contentFor: () => catalog,
  },
  {
    overlayTimeline: true,
    overlayAlerts: false,
    alertDurationMs: 4000,
    scale: 100,
    style: "dark",
    timelineDensity: "comfortable",
    surfaceSizes: { timeline: { width, height: 440 }, alerts: { width: 320, height: 440 } },
    surfaceOpacity: surfaceOpacity.defaults,
  },
);
const canvas = document.querySelector("canvas");
if (canvas === null) {
  throw new Error("Missing canvas");
}
await drawOverlay(canvas, { ...frame, renderAtMs: 0 });
canvas.dataset.ready = "true";
