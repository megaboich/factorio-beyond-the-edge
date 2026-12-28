// What each emulator page reads from its mod. `scripts` names constants in the mod's Lua files
// (read by lua.js, no Factorio needed). `prototypes` picks fields from Factorio's resolved
// prototype dump (`--dump-data`), so inherited values and defaults are the game's own. Every sheet
// the mod ships is also listed under `sheets` by file name, with the frame count, scale, blend mode,
// and tints the prototypes give it.

/**
 * @typedef {Record<string, any>} Dump `data-raw-dump.json`: prototypes by type, then by name
 * @typedef {{ names?: Record<string, string> }} Locale a `*-locale.json` from the dump
 * @typedef {{ file: string | string[], names: string[] }} ScriptSource
 * @typedef {{ dir: string, mod: string, scripts: Record<string, ScriptSource>,
 *   prototypes: (dump: Dump, locale: { recipe: Locale }) => Record<string, unknown> }} PageSource
 */

/**
 * @param {Dump} dump
 * @param {string} type
 * @param {string} name
 */
function proto(dump, type, name) {
  const value = dump[type]?.[name];
  if (!value) throw new Error(`missing prototype ${type}/${name}`);
  return value;
}

/**
 * A colour as Factorio accepts it ({r, g, b}, [r, g, b], 0 to 255 or 0 to 1), as [r, g, b] from 0 to 1.
 * @param {any} color
 * @returns {[number, number, number]}
 */
export function rgb(color) {
  const [r, g, b] = Array.isArray(color) ? color : [color.r ?? 0, color.g ?? 0, color.b ?? 0];
  const scale = r > 1 || g > 1 || b > 1 ? 255 : 1;
  /** @param {number} v */
  const round = (v) => Math.round(v / scale * 1e4) / 1e4;
  return [round(r), round(g), round(b)];
}

/** @param {string} path */
const stem = (path) => path.split("/").pop()?.replace(/\.(png|ogg)$/, "") ?? path;

/**
 * A sound prototype as the files it picks from and their volume.
 * @param {Dump} dump
 * @param {string} name
 */
function sound(dump, name) {
  const value = proto(dump, "sound", name);
  /** @type {{ filename: string, volume?: number }[]} */
  const variations = value.variations ?? [{ filename: value.filename, volume: value.volume }];
  return { files: variations.map((v) => `${stem(v.filename)}.ogg`), volume: variations[0]?.volume ?? value.volume ?? 1 };
}

/**
 * The four short veil sheets share a Lua layout with the burst. Read the final
 * rectangles after sprite_load and the cover size overrides in entities.lua.
 * @param {Dump} dump
 * @param {[[number, number], [number, number]]} box
 */
function opening(dump, box) {
  const back = proto(dump, "animation", "bte-stargate-kawoosh-back").layers;
  const [mist, light, ...front] = proto(dump, "animation", "bte-stargate-kawoosh").layers;
  // The emulator centers the building at (0, 0). The resolved shifts already include VEIL_DY.
  const cx = (box[0][0] + box[1][0]) / 2, cy = (box[0][1] + box[1][1]) / 2;
  /** @param {any} layer */
  const layout = (layer) => ({ sheet: stem(layer.filename), width: layer.width, height: layer.height,
    line_length: layer.line_length, dx: layer.shift[0] - cx, dy: layer.shift[1] - cy });
  // Both mist passes share a texture. All four veil layers advance together.
  /** @param {any[]} layers */
  function sequence(layers) {
    /** @type {number[]} */
    const frames = layers[0].frame_sequence;
    if (layers.some(layer => layer.frame_sequence.join() !== frames.join())) throw new Error("Stargate opening layers out of step");
    return frames.map(frame => frame - 1); // Factorio numbers frames from one.
  }
  if (mist.filename !== light.filename) throw new Error("Expected both opening passes to share the mist sheet");
  return { burst: layout(mist), back: back.map(layout), front: front.map(layout),
    burst_sequence: sequence([mist, light]), veil_sequence: sequence([...back, ...front]) };
}

/** @type {PageSource[]} */
export const PAGES = [
  {
    dir: "spacelab",
    mod: "bte-spacelab",
    scripts: {},
    prototypes(dump, locale) {
      const facility = proto(dump, "assembling-machine", "bte-growth-facility");
      const category = facility.crafting_categories?.[0];
      const recipes = Object.values(dump.recipe ?? {}).filter((r) => r.category === category || r.categories?.includes(category));
      return {
        crafting_speed: facility.crafting_speed,
        energy_usage: facility.energy_usage,
        recipes: recipes.map((r) => ({
          name: r.name,
          label: locale.recipe.names?.[r.name] ?? r.name,
          energy_required: r.energy_required ?? 0.5,
          // The working visualisation channel the recipe lights: the one its tint keeps at full.
          channel: Object.entries(r.crafting_machine_tint ?? {}).find(([, c]) => c.a > 0)?.[0] ?? null
        })),
        // graphics_set.working_visualisations in order: what each draws and when.
        visualisations: facility.graphics_set.working_visualisations.map((/** @type {any} */ v) => {
          const layer = v.animation ? (v.animation.layers?.[0] ?? v.animation) : null;
          return {
            sheet: layer ? stem(layer.filename) : null,
            channel: v.apply_recipe_tint ?? null,
            always_draw: !!v.always_draw,
            fadeout: !!v.fadeout,
            ...(layer ? { frame_count: layer.frame_count ?? 1, animation_speed: layer.animation_speed ?? 1, tint: layer.tint ? rgb(layer.tint) : null,
              blend: layer.blend_mode === "additive" ? "add" : "normal", glow: !!layer.draw_as_glow } : {}),
            ...(v.light ? { light: { size: v.light.size, intensity: v.light.intensity, color: rgb(v.light.color ?? [1, 1, 1]), effect: v.effect ?? null } } : {})
          };
        })
      };
    }
  },
  {
    dir: "warp-drive",
    mod: "bte-warp-drive",
    scripts: {
      warp: { file: "warp-drive/scripts/warp.lua", names: ["CHARGE_SOUND_COUNT", "CHARGE_SOUND_TICKS", "FAILED_ACTIVATION_COOLDOWN_TICKS",
        "WARP_ACTIVATION_SOUND_TICKS", "WARP_BACKGROUND_TICKS", "COOLDOWN_TICKS", "UPDATE_TICKS", "WARP_STREAK_TILES", "WARP_STREAK_MIN",
        "WARP_STREAK_MAX", "WARP_STREAK_LIFE", "WARP_STREAK_SPEED", "WARP_LEVEL_SECONDS", "LIGHTNING_DRIVE_RADIUS",
        "LIGHTNING_DRIVE_STRIKE_CHANCE", "LIGHTNING_BOLT_LENGTH", "SHOCKWAVE_REACHES"] },
      visuals: { file: "warp-drive/scripts/visuals.lua", names: ["LOOP_SPEED", "STATES", "CHARGING_MIN_SPEED", "CHARGING_MAX_SPEED", "CHARGING_MIN_GLOW"] },
      shockwaves: { file: "warp-drive/scripts/shockwaves.lua", names: ["WAVES", "RING", "START", "SPEED", "FADE"] },
      anomalies: { file: "warp-drive/scripts/anomalies.lua", names: ["SHAPES", "EDGE_FADE", "TILES_PER_ANOMALY", "MAX_ANOMALIES", "LIFE_MIN",
        "LIFE_MAX", "FADE", "FIELD_FADE_TICKS", "SOUTH_SPEED", "DRIFT", "SCALE_MIN", "SCALE_MAX", "SPIN", "SATURATION", "BRIGHTNESS"] },
      arcs: { file: "warp-drive/scripts/arcs.lua", names: ["COT", "SPIKE", "SPIKE_TIP", "COIL_REACH", "COILS", "ROUND_DEPTH", "ARC_CHANCE",
        "MIN_TICKS", "MAX_TICKS", "CHARGE_GAP_FULL", "CHARGE_GAP_EMPTY", "CHARGE_FLASH_TICKS"] }
    },
    prototypes(dump) {
      const streak = proto(dump, "optimized-particle", "bte-warp-drive-streak");
      const hum = proto(dump, "simple-entity-with-owner", "bte-warp-drive-field-hum").working_sound;
      const lightning = proto(dump, "lightning", "bte-warp-drive-lightning");
      const cloud = lightning.graphics_set.cloud_background;
      /** @param {string} name */
      const file = (name) => sound(dump, name).files[0] ?? "";
      return {
        streak: {
          life_time: streak.life_time,
          fade_away_duration: streak.fade_away_duration,
          // One picture per shape (a row of the sheet), colour, and size; the tint includes the size's light.
          pictures: streak.pictures.map((/** @type {any} */ p) => ({ tint: rgb(p.tint), scale: p.scale, frame_count: p.frame_count,
            animation_speed: p.animation_speed, shape: Math.round((p.y ?? 0) / p.height) }))
        },
        hum: { file: `${stem(hum.sound.filename)}.ogg`, volume: hum.sound.volume ?? 1, fade_in_ticks: hum.fade_in_ticks, fade_out_ticks: hum.fade_out_ticks },
        lightning: { effect_duration: lightning.effect_duration, source_offset: lightning.source_offset,
          cloud: { frame_count: cloud.frame_count, scale: cloud.scale, tint: rgb(cloud.tint) } },
        sounds: {
          activation: file("bte-warp-drive-activation"),
          deactivation: file("bte-warp-drive-deactivation"),
          background: ["bte-warp-drive-background-01", "bte-warp-drive-background-02"].map(file),
          buzz: Array.from({ length: 20 }, (_, i) => file(`bte-warp-drive-buzz-${String(i + 1).padStart(2, "0")}`)),
          failed: Array.from({ length: 20 }, (_, i) => file(`bte-warp-drive-failed-activation-${String(i + 1).padStart(2, "0")}`))
        }
      };
    }
  },
  {
    dir: "stargate",
    mod: "bte-stargate",
    scripts: {
      gate: { file: ["stargate/scripts/gate.lua", "stargate/scripts/gate_visuals.lua"],
        names: ["RING_Z", "PORTAL_FRONT", "ARRIVAL_DY", "VEIL_LIGHT", "VEIL_LIGHT_UP", "VEIL_LIGHT_STEADY",
        "VEIL_FORM_TICKS", "KAWOOSH", "TRAVEL_TICKS", "FADE_TICKS", "LAMP_TINTS", "LAMP_FADE_TICKS",
        "CONSOLE_TINTS", "CHARGE_TINTS", "CHARGE_FULL"] },
      transfer: { file: "stargate/scripts/transfer.lua", names: ["ARRIVAL_TICKS", "SPLASH_TICKS", "HALO_SCALE", "PERSON_FRINGE",
        "FADE_TICKS", "FADE_INTENSITY", "ARRIVAL_INTENSITY", "CYAN", "EXIT_DISTANCE", "DRIVE_SPEED"] },
      railway: { file: ["stargate/scripts/railway.lua", "stargate/scripts/rail_station.lua"],
        names: ["LAYOUTS", "ARRIVAL_END", "EDGE", "RING_PLANE", "SPEED", "MAX_SPEED", "EASE_LENGTH",
        "SPLASH_FRAMES", "SPLASH_TICKS", "SPLASH_PEAK_TICKS", "DEPART_LEAD_TICKS", "BODY_TICKS", "WHOOSH_SPEED"] },
      construction: { file: "stargate/scripts/construction.lua", names: ["BAR_WIDTH", "BAR_OFFSET"] },
      charge_arcs: { file: "stargate/scripts/charge_arcs.lua", names: ["slope", "radius", "FLASH_TICKS"] },
      entities: { file: "stargate/prototypes/entities.lua", names: ["VEIL_DY", "VEIL_FRAMES", "VEIL_TICKS", "INCOMING_TINT", "INCOMING_TICKS",
        "CONSOLE_LIGHTS", "CHARGE_STEPS"] },
      power_bank: { file: "stargate/scripts/power_bank.lua", names: ["LEAK_PER_SECOND"] }
    },
    prototypes(dump) {
      const plan = proto(dump, "mod-data", "bte-stargate-construction").data;
      const character = proto(dump, "character", "character").collision_box;
      const power = proto(dump, "mod-data", "bte-stargate-power").data;
      const gate = proto(dump, "assembling-machine", "bte-stargate");
      const hum = gate.working_sound.sound;
      return {
        hum: { file: `${stem(hum.filename)}.ogg`, volume: hum.volume },
        opening: opening(dump, gate.collision_box),
        discharge_ticks: power.discharge_ticks,
        build_ticks: plan.build_ticks,
        stages: plan.stages,
        // Half the character's length front to back: how far past the arrival line it appears.
        character_extent: character[1][1],
        sounds: Object.fromEntries(["open", "close", "person", "wagon", "traveller", "vehicle", "train-body", "train-body-loop", "charge-zap"]
          .map((name) => [name, sound(dump, `bte-stargate-${name}`)]))
      };
    }
  }
];

/**
 * Every sheet a mod's prototypes use, by file name without `.png`: the largest frame count, the
 * scale, blend mode, glow and shadow flags, and every tint and animation speed it is drawn with.
 * @param {Dump} dump
 * @param {string} mod
 */
export function sheets(dump, mod) {
  /** @type {Record<string, { frame_count: number, scale: number, blend: "normal" | "add", glow: boolean, shadow: boolean,
   *   tints: [number, number, number][], animation_speeds: number[] }>} */
  const out = {};
  const prefix = `__${mod}__/`;
  /** @param {any} node */
  const visit = (node) => {
    if (Array.isArray(node)) { node.forEach(visit); return; }
    if (!node || typeof node !== "object") return;
    if (typeof node.filename === "string" && node.filename.startsWith(prefix) && node.filename.endsWith(".png")) {
      const name = stem(node.filename);
      const entry = out[name] ??= { frame_count: 1, scale: node.scale ?? 1, blend: "normal", glow: false, shadow: false, tints: [], animation_speeds: [] };
      entry.frame_count = Math.max(entry.frame_count, node.frame_count ?? 1);
      if (node.blend_mode === "additive") entry.blend = "add";
      if (node.draw_as_glow) entry.glow = true;
      if (node.draw_as_shadow) entry.shadow = true;
      if (node.tint) {
        const tint = rgb(node.tint);
        if (!entry.tints.some((t) => t.join() === tint.join())) entry.tints.push(tint);
      }
      if (node.animation_speed !== undefined && !entry.animation_speeds.includes(node.animation_speed)) entry.animation_speeds.push(node.animation_speed);
    }
    for (const value of Object.values(node)) if (value && typeof value === "object") visit(value);
  };
  visit(dump);
  return Object.fromEntries(Object.entries(out).sort(([a], [b]) => a.localeCompare(b)));
}
