import { mount } from "svelte";

import TimelineList from "../../src/lib/timeline-list.svelte";

const target = document.getElementById("app");
if (target === null) {
  throw new Error("Test root not found");
}
mount(TimelineList, {
  props: {
    entries: [
      { label: "Repeated attack", remaining: "10s" },
      { label: "Repeated attack", remaining: "20s" },
    ],
    label: "Timeline",
  },
  target,
});
