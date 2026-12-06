import {
  type CompiledContent,
  compileMergedContent,
  mergeCatalogs,
} from "$src/compiler/compile-content";
import { readCatalogs } from "$src/engine/content-catalog";

import { readGlobalCatalogs } from "./global/messages";

const files = import.meta.glob<string>("./encounters/**/{en.toml,ko.toml,timeline.kdl}", {
  eager: true,
  import: "default",
  query: "?raw",
});

export function loadEncounterAssets(directory: string): CompiledContent {
  const readCatalog = (locale: string) => {
    const path = `${directory}/${locale}.toml`;
    const source = files[path];
    if (source === undefined) {
      throw new Error(`Missing encounter catalog: ${path}`);
    }
    return source;
  };
  const file = `${directory}/timeline.kdl`;
  const catalogs = mergeCatalogs(
    readCatalogs({ en: readCatalog("en"), ko: readCatalog("ko") }),
    readGlobalCatalogs(),
  );
  let compiled: CompiledContent | undefined;
  const compile = () => (compiled ??= compileMergedContent(catalogs, files[file]));
  return {
    catalogs,
    get messageContract() {
      return compile().messageContract;
    },
    get timeline() {
      return compile().timeline;
    },
  };
}
