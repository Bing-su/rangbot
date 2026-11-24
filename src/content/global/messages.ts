import { type Catalogs, readCatalogs } from "$src/engine/content-catalog";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";

let catalogs: Catalogs | undefined;

export function readGlobalCatalogs(): Catalogs {
  catalogs ??= readCatalogs({ en: english, ko: korean });
  return catalogs;
}
