import TimelineList from "$src/lib/timeline/timeline-list.svelte";
import { mount } from "svelte";

const target = document.getElementById("app");
if (target === null) {
  throw new Error("Test root not found");
}
mount(TimelineList, {
  props: {
    alternatives: ["Ice", "Fire", "Thunder"]
      .filter(() => new URLSearchParams(location.search).get("branches") === "three")
      .map((label) => ({
        entries: [{ label, remaining: "+4.0" }],
        label,
      })),
    entries: [
      { label: "Repeated attack", remaining: "10" },
      { label: "Repeated attack", remaining: "20" },
    ],
    label: "Timeline",
    selectionLabel: "After choice",
  },
  target,
});
