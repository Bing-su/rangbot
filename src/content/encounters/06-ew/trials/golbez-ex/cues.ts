function shadowWarnings(step: string) {
  return [
    `fight/${step}/flames-of-eventide-warning`,
    `fight/${step}/shadow/out/flames-of-eventide-warning`,
    `fight/${step}/shadow/in/flames-of-eventide-warning`,
  ] as const;
}

export const flamesOfEventide = [
  ...shadowWarnings("opening"),
  ...shadowWarnings("first-descent"),
  ...shadowWarnings("first-gale"),
  ...shadowWarnings("second-descent"),
] as const;
