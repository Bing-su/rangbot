/* oxlint-disable no-magic-numbers -- The fixture has three visible timeline entries. */
import { expect, test } from "@playwright/test";

import spikeCounts from "../fixtures/spike-counts.json" with { type: "json" };

test("opens the application", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await expect(page).toHaveTitle("cactbot3");
  await expect(page.getByRole("heading", { name: "cactbot3" })).toBeVisible();
  await expect(page.getByText("Development scaffold")).toBeVisible();
  await expect(page.getByRole("heading", { name: "Instruction preview" })).toBeVisible();
  await expect(page.getByText("Example only — not a live encounter.").first()).toBeVisible();
  await expect(page.getByText("Waiting for the example alert.")).toBeVisible();
  await expect(
    page.getByRole("list", { name: "Timeline preview" }).getByRole("listitem"),
  ).toHaveCount(3);
  await expect(
    page.getByRole("list", { name: "Timeline preview" }).getByRole("listitem"),
  ).toHaveText(["Incoming attack 10s", "Move to position 18s", "Follow-up attack 26s"]);
});

test("replays and restarts the example encounter", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await page.clock.fastForward(1000);
  await expect(page.getByText("Move to the northeast cell")).toBeVisible();
  await expect(
    page.getByRole("list", { name: "Timeline preview" }).getByRole("listitem").first(),
  ).toHaveText("Incoming attack 9s");
  await page.clock.fastForward(4000);
  await expect(page.getByText("Waiting for the example alert.")).toBeVisible();
  await page.getByRole("button", { name: "Restart preview" }).click();
  await expect(page.getByText("Waiting for the example alert.")).toBeVisible();
  await expect(
    page.getByRole("list", { name: "Timeline preview" }).getByRole("listitem").first(),
  ).toHaveText("Incoming attack 10s");
});

test("renders the preview in Korean", async ({ page }) => {
  await page.clock.install();
  await page.goto("/tests/browser/korean.html");
  await expect(page.getByRole("heading", { name: "지시 미리보기" })).toBeVisible();
  await expect(page.getByText("실제 전투가 아닌 예시입니다.").first()).toBeVisible();
  await expect(
    page.getByRole("list", { name: "타임라인 미리보기" }).getByRole("listitem"),
  ).toHaveCount(3);
  await expect(
    page.getByRole("list", { name: "타임라인 미리보기" }).getByRole("listitem"),
  ).toHaveText(["공격 예정 10초", "위치 이동 18초", "후속 공격 26초"]);
  await page.clock.fastForward(1000);
  await expect(page.getByText("북동쪽 칸으로 이동")).toBeVisible();
});

test("changes interface and content languages independently", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await page
    .getByRole("group", { name: "Interface language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await Promise.all([
    expect(page.locator("html")).toHaveAttribute("lang", "ko"),
    expect(
      page.getByRole("list", { name: "타임라인 미리보기" }).getByRole("listitem").first(),
    ).toHaveText("Incoming attack 10초"),
  ]);
  await expect(page.getByText("Incoming attack")).toHaveAttribute("lang", "en");
  await page
    .getByRole("group", { name: "전투 콘텐츠 언어" })
    .getByRole("button", { name: "한국어" })
    .click();
  await expect(
    page.getByRole("group", { name: "전투 콘텐츠 언어" }).getByRole("button", { name: "한국어" }),
  ).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByText("공격 예정")).toHaveAttribute("lang", "ko");
  await page.clock.fastForward(1000);
  await expect(page.getByText("북동쪽 칸으로 이동")).toHaveAttribute("lang", "ko");
});

test("marks fallback content with its actual language", async ({ page }) => {
  await page.clock.install();
  await page.goto("/tests/browser/korean.html?fallback=1");
  await expect(page.getByText("Incoming attack")).toHaveAttribute("lang", "en");
  await page.clock.fastForward(1000);
  await expect(page.getByText("Move to the northeast cell")).toHaveAttribute("lang", "en");
});

test("does not show a stale alert after the preview clock skips past it", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await page.clock.fastForward(6000);
  await expect(page.getByText("Waiting for the example alert.")).toBeVisible();
  await expect(page.getByText("Move to the northeast cell")).toHaveCount(0);
});

test("can restart the example after the timeline finishes", async ({ page }) => {
  await page.clock.install();
  await page.goto("/");
  await page.clock.fastForward(30_000);
  await expect(page.getByText("Preview finished. Restart it to play again.")).toBeVisible();
  await page.getByRole("button", { name: "Restart preview" }).click();
  await page.clock.fastForward(1000);
  await expect(page.getByText("Move to the northeast cell")).toBeVisible();
});

test("shows multiple occurrences of the same mechanic", async ({ page }) => {
  await page.goto("/tests/browser/timeline.html");
  await expect(page.getByRole("list", { name: "Timeline" }).getByRole("listitem")).toHaveText([
    "Repeated attack 10s",
    "Repeated attack 20s",
  ]);
});

test("reports missing content translations", async ({ page }) => {
  await page.clock.install();
  await page.goto("/tests/browser/korean.html?missing=1");
  await expect(page.getByText("번역 누락: incoming")).toBeVisible();
  await page.clock.fastForward(1000);
  await expect(page.getByText("번역 누락: move", { exact: true })).toBeVisible();
});

test("accepts valid experimental host counts and ignores invalid messages", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await expect(page.getByText("Experimental ACT host: no status received")).toBeVisible();
  await page.evaluate(
    (data) => globalThis.dispatchEvent(new MessageEvent("message", { data })),
    spikeCounts,
  );
  await expect(page.getByText("Experimental ACT host: 5 live, 2 imported lines")).toBeVisible();
  await expect(
    page.getByText(
      "Candidate prefixes — network zone 1, network cast 2, parsed zone 0, parsed cast 0",
    ),
  ).toBeVisible();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: { imported: 2, kind: "spikeCounts", live: -1 },
      }),
    ),
  );
  await expect(page.getByText("Experimental ACT host: 5 live, 2 imported lines")).toBeVisible();
});

test("requests positioning and reflects the host's lock state", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "positionMessages", messages);
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => messages.push(message),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.evaluate(
    (data) => globalThis.dispatchEvent(new MessageEvent("message", { data })),
    spikeCounts,
  );
  await page.getByRole("button", { name: "Move overlay" }).click();
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "positionMessages"))))
    .toContain("cactbot3:position:on");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { enabled: true, kind: "positionStatus" } }),
    ),
  );
  await page.getByRole("button", { name: "Finish positioning" }).click();
  await expect
    .poll(() => page.evaluate(() => String(Reflect.get(globalThis, "positionMessages"))))
    .toContain("cactbot3:position:off");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { enabled: false, kind: "positionStatus" } }),
    ),
  );
  await expect(page.getByRole("button", { name: "Move overlay" })).toHaveAttribute(
    "aria-pressed",
    "false",
  );
});

// This integration scenario checks the ordering and failure boundary as a whole.
// oxlint-disable-next-line max-statements
test("processes live inputs, skips imports, and clears alerts on loss", async ({ page }) => {
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "overlayMessages", messages);
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => messages.push(message),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  const send = async (data: unknown) =>
      page.evaluate(
        (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
        data,
      ),
    sourceId = "act-1",
    zone = "01|2026-10-30T12:00:00.1234567+09:00|353|E3N|0123456789abcdef",
    cast =
      "20|2026-10-30T12:00:00.1234567+09:00|40000001|Leviathan|3FD2|Wave|10000001|Player|3.0|0|0|0|0|0123456789abcdef";
  await send({ kind: "inputStarted", sourceId });
  await send({ elapsedMs: 0, imported: false, kind: "log", line: zone, sequence: 1, sourceId });
  await send({ elapsedMs: 1, imported: true, kind: "log", line: cast, sequence: 2, sourceId });
  await send({ elapsedMs: 3001, kind: "tick", sequence: 3, sourceId });
  await expect(page.getByText("Look for Wave")).toHaveCount(0);
  await send({ elapsedMs: 3002, imported: false, kind: "log", line: cast, sequence: 4, sourceId });
  await send({ elapsedMs: 6002, kind: "tick", sequence: 5, sourceId });
  await expect(page.getByText("Look for Wave")).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toContain('cactbot3:overlay:{"expiresMs":9002,"image":"iVBOR');
  // Capture the rendered English frame before changing the content language.
  // oxlint-disable-next-line one-var
  const englishFrame = await page.evaluate(() => {
    const messages: unknown = Reflect.get(globalThis, "overlayMessages");
    if (Array.isArray(messages)) {
      return String(messages.at(-1));
    }
    return "";
  });
  await page
    .getByRole("group", { name: "Encounter language" })
    .getByRole("button", { name: "한국어" })
    .click();
  await expect(page.getByText("해일 위치 확인")).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .not.toBe(englishFrame);
  await send({ elapsedMs: 6003, kind: "tick", sequence: 7, sourceId });
  await expect(page.getByText("Input continuity lost; session cleared.")).toBeVisible();
  await expect(page.getByText("Look for Wave")).toHaveCount(0);
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "overlayMessages");
        if (Array.isArray(messages)) {
          return String(messages.at(-1));
        }
        return "";
      }),
    )
    .toBe('cactbot3:overlay:{"expiresMs":null,"image":null,"sequence":7,"sourceId":"act-1"}');
  await send({ elapsedMs: 6004, imported: false, kind: "log", line: cast, sequence: 8, sourceId });
  await send({ elapsedMs: 9004, kind: "tick", sequence: 9, sourceId });
  await expect(page.getByText("Look for Wave")).toHaveCount(0);
  await send({
    elapsedMs: 9005,
    imported: false,
    kind: "log",
    line: "20|bad",
    sequence: 10,
    sourceId,
  });
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
  await expect(page.getByText("Input processing failed.")).toBeVisible();
  await expect(page.getByRole("list", { name: "Recent diagnostics" })).not.toContainText("20|bad");
});

test("reports when live input is in a different zone", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.evaluate(() => {
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "act-1" } }),
    );
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          elapsedMs: 0,
          imported: false,
          kind: "log",
          line: "01|2026-10-30T12:00:00+09:00|123|Example|0123456789abcdef",
          sequence: 1,
          sourceId: "act-1",
        },
      }),
    );
  });
  await expect(page.getByText("Connected; waiting to enter the target zone.")).toBeVisible();
  await page.evaluate(() => {
    globalThis.dispatchEvent(
      new MessageEvent("message", {
        data: {
          elapsedMs: 1,
          imported: false,
          kind: "log",
          line: "01|2026-10-30T12:00:00+09:00|353|Example|0123456789abcdef",
          sequence: 2,
          sourceId: "act-1",
        },
      }),
    );
  });
  await expect(page.getByText("Connected; waiting for a matching alert.")).toBeVisible();
});

test("reports a connection request that receives no response", async ({ page }) => {
  await page.clock.install();
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.clock.fastForward(4000);
  await expect(page.getByText("Input heartbeat timed out; session cleared.")).toBeVisible();
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
});

test("fails closed when the host heartbeat stops", async ({ page }) => {
  await page.clock.install();
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: () => {},
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "inputStarted", sourceId: "act-1" } }),
    ),
  );
  await expect(page.getByText("Connected; waiting for a new zone record.")).toBeVisible();
  await page.clock.fastForward(4000);
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
});

// Exercise the timeout and new-source handshake together.
// oxlint-disable-next-line max-statements
test("reconnects after a delayed host resumes without restoring stale state", async ({ page }) => {
  await page.clock.install();
  await page.addInitScript(() => {
    const messages: string[] = [];
    Reflect.set(globalThis, "reconnectMessages", messages);
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          postMessage: (message: string) => messages.push(message),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  const send = async (data: unknown) =>
    page.evaluate(
      (message) => globalThis.dispatchEvent(new MessageEvent("message", { data: message })),
      data,
    );
  await send({ kind: "inputStarted", sourceId: "old" });
  await expect(page.getByText("Connecting input.")).toBeVisible();
  await expect(page.getByText("Input connected.")).toHaveCount(1);
  await send({
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "01|2026-10-30T12:00:00+09:00|353|Example|0123456789abcdef",
    sequence: 1,
    sourceId: "old",
  });
  await page.clock.fastForward(4000);
  await expect(page.getByText("Input failed; reload to reconnect.")).toBeVisible();
  await expect(page.getByText("Input heartbeat timed out; session cleared.")).toBeVisible();
  await send(spikeCounts);
  await expect(page.getByText("Reconnecting input.")).toBeVisible();
  await expect
    .poll(() =>
      page.evaluate(() => {
        const messages: unknown = Reflect.get(globalThis, "reconnectMessages");
        if (Array.isArray(messages)) {
          return messages.filter(
            (message: unknown) =>
              typeof message === "string" && message.startsWith("cactbot3:start:"),
          ).length;
        }
        return 0;
      }),
    )
    .toBe(2);
  await page.clock.fastForward(3000);
  await send(spikeCounts);
  await page.clock.fastForward(250);
  await expect(page.getByText("Input heartbeat timed out; session cleared.")).toHaveCount(2);
  await send(spikeCounts);
  await send({ kind: "inputStarted", sourceId: "new" });
  await expect(page.getByText("Input connected.")).toHaveCount(2);
  await expect(
    page.getByRole("list", { name: "Recent diagnostics" }).locator("li").first(),
  ).toContainText("Input connected.");
  await expect(page.getByText("Connected; waiting for a new zone record.")).toBeVisible();
});

test("reports overlay decoding failure and recovery", async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, "chrome", {
      configurable: true,
      value: {
        webview: {
          addEventListener: globalThis.addEventListener.bind(globalThis),
          removeEventListener: globalThis.removeEventListener.bind(globalThis),
        },
      },
    });
  });
  await page.goto("/");
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "overlayStatus", ok: false } }),
    ),
  );
  await expect(page.getByText("Could not update the game overlay.")).toBeVisible();
  await expect(page.getByText("Could not update the overlay.")).toBeVisible();
  await page.evaluate(() =>
    globalThis.dispatchEvent(
      new MessageEvent("message", { data: { kind: "overlayStatus", ok: true } }),
    ),
  );
  await expect(page.getByText("Could not update the game overlay.")).toHaveCount(0);
  await expect(page.getByText("Could not update the overlay.")).toBeVisible();
});
