// IDs follow the historical cactbot job table and the input protocol.
const tanks = new Set([1, 3, 19, 21, 32, 37]),
  healers = new Set([6, 24, 28, 33, 40]),
  damage = new Set([
    2, 4, 5, 7, 20, 22, 23, 25, 26, 27, 29, 30, 31, 34, 35, 36, 38, 39, 41, 42, 43,
  ]);

export { damage, healers, tanks };
