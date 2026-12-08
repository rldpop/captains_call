import * as fs from "fs";
import * as path from "path";
import { World, loadDataset } from "./world";

let _world: World | null = null;

/** Game data loaded from functions/player_stats.json (copy of the app's assets/player_stats_online.json, from buildOnlineDataset.js). */
export function world(): World {
  if (!_world) {
    const raw = JSON.parse(fs.readFileSync(path.join(__dirname, "../../player_stats.json"), "utf8"));
    _world = new World(loadDataset(raw));
  }
  return _world;
}

