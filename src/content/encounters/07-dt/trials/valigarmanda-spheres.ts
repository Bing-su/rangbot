const lanes = [
  "northFront",
  "northBack",
  "middleFront",
  "middleBack",
  "southFront",
  "southBack",
] as const;
type Lane = (typeof lanes)[number];
function sphereLane(y: number): Lane {
  // Sphere centers are 5 yalms apart, with the northernmost lane at Y=87.5.
  if (y < 88) {
    return "northFront";
  }
  if (y < 93) {
    return "northBack";
  }
  if (y < 98) {
    return "middleFront";
  }
  if (y < 103) {
    return "middleBack";
  }
  return y < 108 ? "southFront" : "southBack";
}

function collectSphereLane(occupied: readonly Lane[], y: number | ""): readonly Lane[] {
  if (y === "") {
    return occupied;
  }
  const lane = sphereLane(y);
  return occupied.includes(lane) ? occupied : [...occupied, lane];
}

function safeSphereLane(occupied: readonly Lane[]): Lane | undefined {
  return occupied.length === 5 ? lanes.find((lane) => !occupied.includes(lane)) : undefined;
}

export { type Lane, collectSphereLane, safeSphereLane };
