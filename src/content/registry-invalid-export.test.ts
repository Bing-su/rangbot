import { expect, it, vi } from "vite-plus/test";

vi.mock("./encounters/00-misc/summerford-test/encounter", () => ({
  encounter: () => ({ id: "summerford", zoneId: "86" }),
}));

it("rejects a discovered function that was not created by defineEncounter", async () => {
  await expect(import("./registry")).rejects.toThrow(
    "Expected an encounter exported with defineEncounter: ./encounters/00-misc/summerford-test/encounter.ts",
  );
}, 5000);
