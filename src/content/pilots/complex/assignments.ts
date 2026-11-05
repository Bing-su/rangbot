const assignments = (
  players: readonly string[],
  rows: readonly Readonly<{ player: string; slot: string }>[],
  capacity: Readonly<Record<string, number>>,
): readonly string[] => {
  const errors: string[] = [];
  for (const player of players) {
    const count = rows.filter((row) => row.player === player).length;
    if (count !== 1) {
      errors.push(`${player}: expected one assignment, got ${count}`);
    }
  }
  for (const row of rows) {
    if (!players.includes(row.player)) {
      errors.push(`${row.player}: outside roster`);
    }
    if (capacity[row.slot] === undefined) {
      errors.push(`${row.slot}: unknown slot`);
    }
  }
  for (const [slot, limit] of Object.entries(capacity)) {
    if (rows.filter((row) => row.slot === slot).length !== limit) {
      errors.push(`${slot}: expected ${limit} occupants`);
    }
  }
  return errors;
};

export { assignments };
