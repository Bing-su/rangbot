import path from "node:path";
import { pathToFileURL } from "node:url";

import { vi } from "vite-plus/test";
import { z } from "zod";

interface SourcePopup {
  OnJobChange: (event: { detail: { name: string; job: string } }) => void;
  OnChangeZone: (event: { zoneID: number; zoneName: string }) => void;
  OnNetLog: (event: { rawLine: string; line: string[] }) => void;
  Reset: () => void;
  HookOverlays: () => void;
  AddDebugInstructions: () => void;
  _createTextFor: (
    helper: { readonly now: number },
    text: string,
    severity: string,
    key: string,
    duration: number,
  ) => void;
}
interface PopupConstructor {
  new (
    options: PopupOptions,
    timeline: TimelineStub,
    files: Record<string, z.output<typeof triggerSet>>,
  ): SourcePopup;
  prototype: SourcePopup;
}
interface PopupOptions {
  AudioAllowed: boolean;
  SpokenAlertsEnabled: boolean;
  SoundAlertsEnabled: boolean;
  ParserLanguage: string;
  AlertsLanguage: string;
}
interface TimelineStub {
  IsReady: () => boolean;
  SetTimelines: () => void;
  StopCombat: () => void;
}
type HostOverride = (
  name: string,
  handler: (request: { text: string }) => Promise<{ combatants?: unknown[] }>,
) => void;
interface CactbotRun {
  display: { atMs: number; text: string; severity: string; durationMs: number }[];
  speech: { atMs: number; text: string }[];
  log: (rawLine: string) => void;
  reset: () => void;
}

const callable = z.function();
const triggerSet = z.looseObject({ triggers: z.array(z.unknown()) });

async function loadRuntime(source: string, encounterFile: string) {
  const load = async <Schema extends z.ZodType>(
    relativePath: string,
    schema: Schema,
  ): Promise<z.output<Schema>> =>
    schema.parse(
      await import(/* @vite-ignore */ pathToFileURL(path.join(source, relativePath)).href),
    );
  // Revision checks belong to the suite; validate the dynamic module boundary here.
  const [runtime, defaults, content, overlay] = await Promise.all([
    load(
      "ui/raidboss/popup-text.ts",
      z.object({
        PopupText: z.custom<PopupConstructor>((value) => callable.safeParse(value).success),
      }),
    ),
    load("ui/raidboss/raidboss_options.ts", z.object({ default: z.looseObject({}) })),
    load(encounterFile, z.object({ default: triggerSet })),
    load(
      "resources/overlay_plugin_api.ts",
      z.object({
        setOverlayHandlerOverride: z.custom<HostOverride>(
          (value) => callable.safeParse(value).success,
        ),
      }),
    ),
  ]);
  return {
    ...runtime,
    ...overlay,
    options: defaults.default,
    content: content.default,
  };
}

// Replace only browser/host boundaries. Upstream owns matching, timing, suppression,
// promises, output strings and speech. Timeline rendering is outside this adapter.
export async function cactbotRuntime(
  source: string,
  language: "en" | "ko",
  combatants: unknown[],
  encounter: { file: string; zoneId: number; job: string; combatantDelayMs?: number },
): Promise<CactbotRun> {
  vi.stubGlobal("window", globalThis);
  vi.stubGlobal("document", { getElementById: () => null, addEventListener: vi.fn<() => void>() });
  vi.stubGlobal("location", { search: "" });
  vi.stubGlobal("OverlayPluginApi", {
    ready: true,
    callHandler: (_message: string, callback?: (value: string) => void) => callback?.("{}"),
  });
  const upstream = await loadRuntime(source, encounter.file),
    display: CactbotRun["display"] = [],
    speech: CactbotRun["speech"] = [];
  vi.spyOn(upstream.PopupText.prototype, "HookOverlays").mockImplementation(vi.fn());
  vi.spyOn(upstream.PopupText.prototype, "AddDebugInstructions").mockImplementation(vi.fn());
  vi.spyOn(upstream.PopupText.prototype, "_createTextFor").mockImplementation(
    (_helper, text, severity, _key, duration) => {
      display.push({ atMs: Date.now(), text, severity, durationMs: duration * 1000 });
    },
  );
  upstream.setOverlayHandlerOverride("getCombatants", async () => {
    if (encounter.combatantDelayMs !== undefined) {
      await new Promise((resolve) => setTimeout(resolve, encounter.combatantDelayMs));
    }
    return { combatants };
  });
  upstream.setOverlayHandlerOverride("cactbotSay", async ({ text }) => {
    speech.push({ atMs: Date.now(), text });
    return {};
  });
  const options = {
    ...upstream.options,
    AudioAllowed: false,
    SpokenAlertsEnabled: true,
    SoundAlertsEnabled: false,
    ParserLanguage: "en",
    AlertsLanguage: language,
  };
  const popup = new upstream.PopupText(
    options,
    { IsReady: () => true, SetTimelines: vi.fn<() => void>(), StopCombat: vi.fn<() => void>() },
    { [encounter.file]: upstream.content },
  );
  // Bypass the device permission prompt; speech is captured by the host override.
  options.AudioAllowed = true;
  popup.OnJobChange({ detail: { name: "Player", job: encounter.job } });
  popup.OnChangeZone({ zoneID: encounter.zoneId, zoneName: encounter.file });
  return {
    display,
    speech,
    log: (rawLine: string): void => popup.OnNetLog({ rawLine, line: rawLine.split("|") }),
    reset: (): void => popup.Reset(),
  };
}
