import {
  extractTriggerMessages,
  triggerMessageSchema,
} from "$project/scripts/cactbot/trigger-messages";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const source = (output: string) => ({
    path: "encounter.ts",
    source: `export default { triggers: [{ id: 'Example', outputStrings: { ${output} } }] };`,
  }),
  selection = { message: triggerMessageSchema.parse({ trigger: "Example", output: "text" }) };

describe("generic reaction message extraction", () => {
  it("reads literals after a spread without executing it and converts interpolation", () => {
    expect(
      extractTriggerMessages(
        source("...mustNotExecute(), text: { en: '${player}', ko: '${player} 대상' }"),
        selection,
      ),
    ).toMatchObject([
      { key: "message", en: "{{player}}", ko: "{{player}} 대상", path: "encounter.ts", line: 1 },
    ]);
  });

  it.each([
    ["text: { en: 'a', ko: 'b' }, ...unknown", "shadow"],
    ["text: { en: 'a', ko: 'b' }, text: { en: 'c', ko: 'd' }", "Duplicate"],
    ["[dynamic]: { en: 'a', ko: 'b' }", "Computed"],
    ["text: { en: '${player.name}', ko: 'b' }", "Computed interpolation"],
    ["text: compute()", "Static extraction"],
    ["text: { en: '${unfinished', ko: 'b' }", "Unsupported interpolation"],
  ])("rejects unresolved output semantics: %s", (output, reason) => {
    expect(() => extractTriggerMessages(source(output), selection)).toThrow(reason);
  });

  it("requires both locales and exactly one selected trigger", () => {
    expect(() => extractTriggerMessages(source("text: { en: 'a' }"), selection)).toThrow("ko");
    expect(() =>
      extractTriggerMessages({ path: "empty.ts", source: "export default {};" }, selection),
    ).toThrow("Expected one trigger");
  });

  it("substitutes reviewed locale-specific values without executing callbacks", () => {
    const selections = {
      message: triggerMessageSchema.parse({
        trigger: "Example",
        output: "text",
        values: {
          dir: { en: '$t(global.dirSW, {"lng":"en"})', ko: '$t(global.dirSW, {"lng":"ko"})' },
        },
      }),
    };
    expect(
      extractTriggerMessages(
        source("text: { en: '${dir} (Stay)', ko: '${dir} (그대로)' }"),
        selections,
      ),
    ).toMatchObject([
      {
        en: '$t(global.dirSW, {"lng":"en"}) (Stay)',
        ko: '$t(global.dirSW, {"lng":"ko"}) (그대로)',
      },
    ]);
  });
});
