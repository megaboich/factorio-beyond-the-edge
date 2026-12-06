-- The gate in three forms, all 14x14 on one footprint so each replaces the last in place
-- (scripts/construction.lua):
--   bte-stargate-construction-site   a chest the player fills with the bill of materials
--   bte-stargate-assembling          the gate going up over a minute, through one picture per stage
--   bte-stargate                     the finished gate; cannot be mined or deconstructed, only destroyed
-- Sprites are rendered by tools/sprites (models/stargate*.js): main, shadow, and additive glow-lights,
-- and for the finished gate the animated veil shown while the portal is open.
--
-- The finished gate is an assembling machine running a hidden recipe with no ingredients or results
-- (prototypes/recipes.lua) on a void energy source. That gives it a circuit connection with the
-- standard enable condition, and scripts/gate.lua stops it working while the portal is closed. Its power is a hidden
-- companion, bte-stargate-capacitor: an electric energy interface over the same footprint whose
-- buffer must be full before the gate opens and which draws the open portal's upkeep. Its building
-- and status lights are another companion, bte-stargate-body (cyan, or red while short of power),
-- and the open portal's veil two more (bte-stargate-veil, bte-stargate-veil-top).
local construction = require("prototypes.construction")

local site_sprites = "__bte-stargate__/graphics/entity/construction-site/construction-site-"
local assembling_sprites = "__bte-stargate__/graphics/entity/assembling/assembling-"
local gate_sprites = "__bte-stargate__/graphics/entity/stargate/stargate-"

-- The building's centre is one tile south-east of its origin (see `footprint`), so its sprites are too.
-- Registration of the original portal sheets against the remodeled emitter lip,
-- in tiles (six pixels at 64 px/tile). Rail and physical transit anchors stay fixed.
local VEIL_DY = 6 / 64
local function sprite(path, options, dy)
  options.scale = options.scale or 0.5
  options.priority = "high"
  options.shift = {1, 1 + (dy or 0)}
  return util.sprite_load(path, options)
end

local function picture(path, glow)
  local layers = {
    sprite(path .. "main", {}),
    sprite(path .. "shadow", {draw_as_shadow = true})
  }
  if glow then
    layers[#layers + 1] = sprite(path .. "glow-lights", {blend_mode = "additive", draw_as_glow = true})
  end
  return {layers = layers}
end

-- One picture per stage; the runtime switches `graphics_variation` as the build progresses. The first
-- stage is the construction site's own picture, so the site does not visibly change when its delivery
-- is complete.
local stage_sprites = {site_sprites}
for stage = 1, 5 do
  stage_sprites[stage + 1] = assembling_sprites .. stage .. "-"
end
if #stage_sprites ~= construction.stages then
  error("bte-stargate: construction.stages must match the number of stage pictures")
end
local stage_pictures = {}
for stage, path in ipairs(stage_sprites) do
  stage_pictures[stage] = picture(path, false)
end
-- The same stages frozen (Aquilo, unheated; tools/sprites/lib/frost.js), as variations stages + 1
-- to 2 * stages: scripts/construction.lua shows these while the site's thermometer is frozen.
for stage, path in ipairs(stage_sprites) do
  stage_pictures[#stage_sprites + stage] = {layers = {
    sprite(path .. "frozen", {}),
    sprite(path .. "shadow", {draw_as_shadow = true})
  }}
end

-- The 2x2 build grid snaps a 14-tile entity's origin to even coordinates, but the layout wants the
-- building centred on odd ones: rails sit at odd coordinates, and four tiles of platform, a rail, a
-- two-tile gap, a rail, and four more tiles then fall on whole rail cells with the building's edges on
-- cell edges. So the boxes (and sprites) are offset by one tile each way from the origin, which the
-- runtime must allow for: the building's centre is its position plus (1, 1).
local footprint = {
  collision_box = {{-5.9, -5.9}, {7.9, 7.9}},
  selection_box = {{-6, -6}, {8, 8}},
  -- The ring rises about nine tiles above the platform.
  drawing_box_vertical_extension = 9
}

-- The veil: VEIL_FRAMES frames that loop once every VEIL_TICKS ticks, matching models/stargate.js.
local VEIL_FRAMES = 48
local VEIL_TICKS = 192

-- At the foot of the west tower's front face; one per direction, though the gate never rotates.
local connector = {
  variation = 26, main_offset = util.by_pixel(-150, 150), shadow_offset = util.by_pixel(-146, 154), show_shadow = true
}
local gate_connector = circuit_connector_definitions.create_vector(universal_connector_template,
  {connector, connector, connector, connector})

local function building(properties)
  for key, value in pairs(footprint) do
    properties[key] = value
  end
  -- The 2x2 grid rails use.
  properties.build_grid_size = 2
  properties.allow_copy_paste = false
  -- Surface conditions exist only with the space travel feature (Space Age); without it there are no
  -- zero-gravity surfaces to keep the gate off.
  if feature_flags["space_travel"] then
    properties.surface_conditions = {{property = "gravity", min = 0.1}}
  end
  properties.corpse = "bte-stargate-remnants"
  properties.dying_explosion = "big-explosion"
  properties.impact_category = "stone"
  properties.resistances = {
    {type = "impact", percent = 100},
    {type = "fire", percent = 80},
    {type = "acid", percent = 50}
  }
  return properties
end

data:extend({
  -- What a destroyed gate leaves, at any stage: its floor and wreckage (models/stargate-ruin.js).
  {
    type = "corpse",
    name = "bte-stargate-remnants",
    localised_name = {"remnant-name", {"entity-name.bte-stargate"}},
    icon = "__bte-stargate__/graphics/icons/stargate.png",
    icon_size = 64,
    flags = {"placeable-neutral", "not-on-map"},
    hidden_in_factoriopedia = true,
    subgroup = "remnants",
    order = "z[bte]-a[stargate]",
    selection_box = footprint.selection_box,
    tile_width = 14,
    tile_height = 14,
    selectable_in_game = false,
    time_before_removed = 60 * 60 * 15,
    expires = false,
    final_render_layer = "remnants",
    remove_on_tile_placement = false,
    animation = {layers = {
      sprite("__bte-stargate__/graphics/entity/remnants/remnants-main", {}),
      sprite("__bte-stargate__/graphics/entity/remnants/remnants-shadow", {draw_as_shadow = true})
    }}
  },
  building({
    type = "container",
    name = "bte-stargate-construction-site",
    icon = "__bte-stargate__/graphics/icons/construction-kit.png",
    icon_size = 64,
    flags = {"placeable-neutral", "player-creation"},
    minable = {mining_time = 1, result = "bte-stargate-construction-kit"},
    max_health = 3000,
    -- One filtered slot per stack of each material; data-final-fixes.lua sets the size and filters
    -- once every mod has had its say on stack sizes.
    inventory_size = 1,
    inventory_type = "with_filters_and_bar",
    quality_affects_inventory_size = false,
    open_sound = {filename = "__base__/sound/machine-open.ogg", volume = 0.5},
    close_sound = {filename = "__base__/sound/machine-close.ogg", volume = 0.5},
    picture = picture(site_sprites, false)
  }),
  building({
    type = "simple-entity-with-owner",
    name = "bte-stargate-assembling",
    icon = "__bte-stargate__/graphics/icons/construction-kit.png",
    icon_size = 64,
    flags = {"placeable-neutral", "player-creation", "get-by-unit-number", "not-deconstructable",
      "not-blueprintable", "not-rotatable", "not-upgradable"},
    max_health = 5000,
    random_variation_on_create = false,
    pictures = stage_pictures
  }),
  building({
    type = "assembling-machine",
    name = "bte-stargate",
    icon = "__bte-stargate__/graphics/icons/stargate.png",
    icon_size = 64,
    flags = {"placeable-neutral", "player-creation", "get-by-unit-number", "not-deconstructable",
      "not-blueprintable", "not-rotatable", "not-upgradable"},
    max_health = 20000,
    -- Freezes where entities need heating (Aquilo) unless heat pipes keep it warm; scripts/gate.lua
    -- then keeps it from charging or opening, while it still receives travellers. Freezing exists only
    -- with its feature (Space Age).
    heating_energy = feature_flags["freezing"] and "1MW" or nil,
    -- Alert icons (frozen, and the like) and alt-mode icons on the footprint's centre, one tile south-east
    -- of the origin; alert_icon_shift is what moves the frozen icon (seen in game).
    alert_icon_shift = {1, 1},
    icon_draw_specification = {shift = {1, 1}},
    -- A building's mask without `player` and `is_object`, the two layers characters collide on, so they
    -- walk through the footprint and can step into the portal (scripts/gate.lua).
    collision_mask = {layers = {item = true, meltable = true, object = true, water_tile = true,
      is_lower_object = true}},
    crafting_categories = {"bte-stargate-portal"},
    fixed_recipe = "bte-stargate-portal",
    crafting_speed = 1,
    -- Powered through bte-stargate-capacitor instead.
    energy_usage = "1W",
    energy_source = {type = "void"},
    module_slots = 0,
    allowed_effects = {},
    effect_receiver = {uses_module_effects = false, uses_beacon_effects = false, uses_surface_effects = false},
    show_recipe_icon = false,
    show_recipe_icon_on_map = false,
    circuit_connector = gate_connector,
    circuit_wire_max_distance = 9,
    open_sound = {filename = "__base__/sound/machine-open.ogg", volume = 0.5},
    close_sound = {filename = "__base__/sound/machine-close.ogg", volume = 0.5},
    -- The open gate's hum (resources/audio/generate.py); the machine works exactly while the portal
    -- is open, so the engine loops it then. It fades in under the end of bte-stargate-open.
    working_sound = {
      sound = {filename = "__bte-stargate__/resources/audio/stargate-hum.ogg", volume = 0.8},
      fade_in_ticks = 90,
      fade_out_ticks = 30,
      audible_distance_modifier = 1.5,
      max_sounds_per_prototype = 3
    },
    -- The ground-layer companion owns the layout; the machine itself casts only the shadow.
    graphics_set = {animation = {layers = {sprite(gate_sprites .. "shadow", {draw_as_shadow = true})}}}
  })
})

-- Invisible blocks over the gate's machinery, placed by scripts/gate.lua: the west and east strips
-- (capacitor banks, towers, housings, and the ring's sides), the control cabinet at the front left, and
-- the capacitor rack at the front right. The rest, the lanes through the ring and the floor in front
-- of and behind it, is open.
--
-- They sit on their own collision layer, which data-final-fixes.lua adds to ground characters,
-- spidertron and pentapod legs, cars and tanks, and ground units (prototypes that collide on
-- `player`), keeping a dedicated layer off player ghosts, buildings, and modded flying vehicles.
local function barrier(name, half_width, half_depth)
  return {
    type = "simple-entity-with-owner",
    name = name,
    icon = "__bte-stargate__/graphics/icons/stargate.png",
    icon_size = 64,
    flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game",
      "not-upgradable", "no-copy-paste", "not-in-kill-statistics"},
    hidden = true,
    selectable_in_game = false,
    allow_copy_paste = false,
    collision_box = {{-half_width, -half_depth}, {half_width, half_depth}},
    collision_mask = {layers = {["bte-stargate-barrier"] = true}},
    picture = util.empty_sprite()
  }
end

-- Sizes match the offsets in scripts/gate.lua (BARRIERS).
data:extend({
  {type = "collision-layer", name = "bte-stargate-barrier"},
  barrier("bte-stargate-side-block", 1.975, 5.275),
  barrier("bte-stargate-cabinet-block", 0.8, 0.5),
  barrier("bte-stargate-rack-block", 0.8, 1.3)
})

-- Keep the existing ring anchor so all companion sheets use the same shift. Only the arch
-- draws above travellers; neither the body nor the veil sorts against them by position.
local BODY = 2
local function part(name, options)
  options = options or {}
  options.scale, options.priority, options.shift = 0.5, "high", {0, -BODY}
  return util.sprite_load(gate_sprites .. name, options)
end

-- Status lamp tints: cyan ready, red alarm, and yellow while the gate starts up.
local LAMP_TINTS = {cyan = {47, 210, 255}, red = {255, 42, 26}, yellow = {255, 196, 32}}
local function lamps(name, alarm)
  return part(name, {blend_mode = "additive", draw_as_glow = true,
    tint = LAMP_TINTS[alarm == true and "red" or alarm or "cyan"]})
end

local function companion(name, render_layer, picture)
  local entity = {
    type = "simple-entity-with-owner",
    name = name,
    icon = "__bte-stargate__/graphics/icons/stargate.png",
    icon_size = 64,
    localised_name = {"entity-name.bte-stargate"},
    flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game",
      "not-upgradable", "no-copy-paste", "not-in-kill-statistics"},
    hidden = true,
    selectable_in_game = false,
    allow_copy_paste = false,
    -- Collides with nothing; the box only tells the renderer how far the picture reaches, the whole
    -- footprint around a position BODY tiles south of its centre.
    collision_box = {{-7, -7 - BODY}, {7, 7 - BODY}},
    collision_mask = {layers = {}},
    drawing_box_vertical_extension = 9,
    render_layer = render_layer,
    random_variation_on_create = false
  }
  if picture == "main" then
    -- Three states share one ground image per layout. Both double-track layouts use
    -- the same base and add only their small direction arrows, including while frozen.
    entity.pictures = {}
    for _, layout in ipairs({{"main"}, {"main-single"}, {"main-double", "chevrons-right"}, {"main-double", "chevrons-left"}}) do
      for state = 1, 3 do
        local suffix = layout[1]:sub(5)
        local layers
        if state == 3 then
          layers = {part("frost")}
          if suffix ~= "" then layers[2] = part("frozen-ramp" .. suffix) end
        else
          layers = {part(layout[1]), lamps("glow-lights" .. suffix, state == 2),
            part("glow-locks" .. suffix, {blend_mode = "additive", draw_as_glow = true})}
        end
        if layout[2] then layers[#layers + 1] = part(layout[2]) end
        entity.pictures[#entity.pictures + 1] = {layers = layers}
      end
    end
    -- Unlit (no power reaches the gate): the base sheets alone, whose lenses are already dark and
    -- matte, as variations 13 to 16, one per layout, after the twelve above.
    for _, layout in ipairs({{"main"}, {"main-single"}, {"main-double", "chevrons-right"}, {"main-double", "chevrons-left"}}) do
      local layers = {part(layout[1])}
      if layout[2] then layers[2] = part(layout[2]) end
      entity.pictures[#entity.pictures + 1] = {layers = layers}
    end
    -- Starting up (discharge and veil formation): yellow lamps, as variations 17 to 20, one per layout.
    for _, layout in ipairs({{"main"}, {"main-single"}, {"main-double", "chevrons-right"}, {"main-double", "chevrons-left"}}) do
      local suffix = layout[1]:sub(5)
      local layers = {part(layout[1]), lamps("glow-lights" .. suffix, "yellow"),
        part("glow-locks" .. suffix, {blend_mode = "additive", draw_as_glow = true})}
      if layout[2] then layers[#layers + 1] = part(layout[2]) end
      entity.pictures[#entity.pictures + 1] = {layers = layers}
    end
  elseif picture == "top" then
    local locks = part("glow-locks-high", {blend_mode = "additive", draw_as_glow = true})
    entity.pictures = {{layers = {part("top"), lamps("glow-lights-high", false), locks}},
      {layers = {part("top"), lamps("glow-lights-high", true), locks}}, {layers = {part("top-frozen")}},
      {layers = {part("top")}}, {layers = {part("top"), lamps("glow-lights-high", "yellow"), locks}}}
  else
    -- Phase variations all reuse the same sheets. The first loop frame follows the opening.
    local speed = VEIL_FRAMES / VEIL_TICKS
    local options = {scale = 0.5, priority = "high", shift = {0, -BODY + VEIL_DY}, animation_speed = speed, draw_as_glow = true}
    entity.random_variation_on_create = false
    entity.animations = {}
    for start = 0, VEIL_FRAMES - 1 do
      local sequence, still = {}, {}
      for frame = 0, VEIL_FRAMES - 1 do
        sequence[frame + 1] = (frame - start) % VEIL_FRAMES + 1
        still[frame + 1] = 1
      end
      local layers = {
        util.sprite_load(gate_sprites .. "cover-veil-" .. picture, util.merge({options, {frame_count = 1, frame_sequence = still}})),
        util.sprite_load(gate_sprites .. "glow-veil-" .. picture,
          util.merge({options, {scale = 1, frame_count = VEIL_FRAMES, frame_sequence = sequence, blend_mode = "additive"}}))
      }
      entity.animations[start + 1] = {layers = layers}
    end
  end
  return entity
end
-- The veil is drawn twice, whole: a back part under every entity, over the track and the floor,
-- and a front part over every entity, its cover clear over the bottom 10% and opaque from 90% of
-- the way up, with the light split between them in the same proportion (models/stargate.js,
-- lib/stargate-parts.js veilFront). Seen from the game's camera, what lies behind the ring shows
-- higher up the veil, so it fades into the portal under the front part, while things in front of
-- the ring overlap only the thin bottom of its gradient; neither part sorts with entities, so the
-- veil has no seam. scripts/gate.lua places both only while the portal is open.
data:extend({
  companion("bte-stargate-body", "floor-mechanics", "main"),
  companion("bte-stargate-top", "elevated-object", "top"),
  companion("bte-stargate-veil", "lower-object-above-shadow", "back"),
  companion("bte-stargate-veil-top", "elevated-higher-object", "front")
})

-- The construction site's frozen picture, placed by scripts/construction.lua over a site whose
-- thermometer is frozen. A chest has one picture, so this covers it: it stands a hair south of the
-- site so Factorio draws it after the site, its picture shifted back by as much.
local FROST_DY = 0.05
data:extend({{
  type = "simple-entity-with-owner",
  name = "bte-stargate-site-frost",
  icon = "__bte-stargate__/graphics/icons/construction-kit.png",
  icon_size = 64,
  localised_name = {"entity-name.bte-stargate-construction-site"},
  flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game",
    "not-upgradable", "no-copy-paste", "not-in-kill-statistics"},
  hidden = true,
  selectable_in_game = false,
  collision_box = {{-5.9, -5.9 - FROST_DY}, {7.9, 7.9 - FROST_DY}},
  collision_mask = {layers = {}},
  drawing_box_vertical_extension = 9,
  render_layer = "object",
  picture = {layers = {util.sprite_load(site_sprites .. "frozen", {scale = 0.5, priority = "high", shift = {1, 1 - FROST_DY}})}}
}})

-- Whether a construction site or a gate under construction is heated. Neither a chest nor a simple
-- entity can freeze, so this hidden machine over the same footprint does, as the finished gate
-- would: with the gate's heating need, so a warm site promises a warm gate. scripts/construction.lua
-- reads its `frozen`; it works nothing and collides with nothing.
data:extend({{
  type = "assembling-machine",
  name = "bte-stargate-thermometer",
  icon = "__bte-stargate__/graphics/icons/stargate.png",
  icon_size = 64,
  localised_name = {"entity-name.bte-stargate-construction-site"},
  flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game",
    "not-upgradable", "no-copy-paste", "not-in-kill-statistics", "not-rotatable"},
  hidden = true,
  selectable_in_game = false,
  collision_box = footprint.collision_box,
  collision_mask = {layers = {}},
  heating_energy = feature_flags["freezing"] and "1MW" or nil,
  -- No frozen icon of its own: the site's frozen picture says it.
  alert_icon_scale = 0,
  icon_draw_specification = {scale = 0, scale_for_many = 0},
  crafting_categories = {"bte-stargate-portal"},
  crafting_speed = 1,
  energy_usage = "1W",
  energy_source = {type = "void"},
  module_slots = 0,
  allowed_effects = {},
  show_recipe_icon = false,
  show_recipe_icon_on_map = false
}})

-- The portal forming and collapsing (models/stargate.js, half-res baked cover+glow), played once
-- by scripts/gate.lua. Opening plays the 15 frames forward (holding the last frame one extra slot
-- to cover the 3-tick wait for the veil companions); closing plays the same 15 frames in reverse.
local OPENING_FRAMES = 15
local opening_sequence, closing_sequence = {}, {}
for frame = 1, OPENING_FRAMES + 1 do
  opening_sequence[frame] = math.min(frame, OPENING_FRAMES)
end
for frame = OPENING_FRAMES, 1, -1 do
  closing_sequence[#closing_sequence + 1] = frame
end
local opening_anim = sprite(gate_sprites .. "opening", {
  scale = 1,
  frame_count = OPENING_FRAMES,
  frame_sequence = opening_sequence,
  draw_as_glow = true
}, VEIL_DY)
opening_anim.type = "animation"
opening_anim.name = "bte-stargate-opening"
local closing_anim = table.deepcopy(opening_anim)
closing_anim.name = "bte-stargate-closing"
closing_anim.frame_sequence = closing_sequence
data:extend({opening_anim, closing_anim})

-- The veil's reaction to a traveller: PASSAGE_FRAMES frames over TRANSIT_TICKS (half-res, drawn at
-- scale 1), drawn once over the open gate by scripts/transfer.lua (models/stargate.js, glow-passage).
local PASSAGE_FRAMES = 32
local passage = sprite(gate_sprites .. "glow-passage", {
  scale = 1,
  frame_count = PASSAGE_FRAMES,
  blend_mode = "additive",
  draw_as_glow = true
}, VEIL_DY)
passage.type = "animation"
passage.name = "bte-stargate-passage"
-- The same ripples converging, for a traveller stepping out of the partner gate.
local arrival = table.deepcopy(passage)
arrival.name = "bte-stargate-arrival"
arrival.frame_sequence = {}
for frame = PASSAGE_FRAMES, 1, -1 do
  arrival.frame_sequence[#arrival.frame_sequence + 1] = frame
end
data:extend({passage, arrival})

-- One train carriage passing the veil (models/stargate.js, glow-splash): SPLASH_FRAMES frames at four
-- ticks each (half-res, drawn at scale 1), drawn once at the carriage's lane by scripts/railway.lua.
local SPLASH_FRAMES = 16
local splash = sprite(gate_sprites .. "glow-splash", {
  scale = 1,
  frame_count = SPLASH_FRAMES,
  blend_mode = "additive",
  draw_as_glow = true
}, VEIL_DY)
splash.type = "animation"
splash.name = "bte-stargate-splash"
data:extend({splash})

-- The gate's power: a hidden electric energy interface over the whole footprint, so any pole whose
-- supply area reaches the gate powers it. The gate's store (the `bte-stargate-power` mod-data
-- capacity) is kept by scripts/gate.lua, which draws through this interface as an ordinary consumer with an
-- adaptive request (50 MW steps) and empties it into the store every few ticks.
data:extend({
  {
    type = "electric-energy-interface",
    name = "bte-stargate-capacitor",
    icon = "__bte-stargate__/graphics/icons/stargate.png",
    icon_size = 64,
    localised_name = {"entity-name.bte-stargate"},
    flags = {"placeable-off-grid", "not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game",
      "not-upgradable", "no-copy-paste", "not-in-kill-statistics"},
    hidden = true,
    selectable_in_game = false,
    allow_copy_paste = false,
    collision_box = {{-6.9, -6.9}, {6.9, 6.9}},
    collision_mask = {layers = {}},
    energy_source = {
      type = "electric",
      usage_priority = "secondary-input",
      buffer_capacity = "1J",
      input_flow_limit = "1250MW",
      output_flow_limit = "0W"
    },
    energy_usage = "0W",
    picture = util.empty_sprite()
  },
  {
    type = "mod-data",
    name = "bte-stargate-power",
    -- The gate's power, in joules and watts (docs/power.md): the store, which must be full to
    -- open; the open portal's upkeep; the most a closed gate charges at, and the most an open one
    -- refills at beyond its upkeep (each plus the leak).
    data = {capacity = 10e9, upkeep = 1e9, charge_rate = 1e9, refill = 200e6, discharge_ticks = 60}
  }
})

-- Fixed endpoints on the two field locks. Only the Tesla beam's graphics are used; without Space Age,
-- the Destroyer's electric beam stands in.
local charge_arc = table.deepcopy(data.raw.beam["chain-tesla-turret-beam-bounce"])
if not charge_arc then
  charge_arc = table.deepcopy(data.raw.beam["electric-beam"])
  -- The Destroyer aims half a tile up, at its target's body; the arc's segments must meet exactly.
  charge_arc.target_offset = nil
end
charge_arc.name = "bte-stargate-charge-arc"
charge_arc.action = nil
charge_arc.working_sound = nil
charge_arc.random_target_offset = false
-- charge_arcs.lua lights the whole flash rather than repeating directional
-- ground sprites at every joint in the jagged beam.
charge_arc.graphics_set.ground = nil
data:extend({charge_arc})

-- Runtime playback can only attenuate, so give the bolt its own louder copy.
local zap = table.deepcopy(data.raw.accumulator.accumulator.close_sound)
zap.type, zap.name, zap.volume = "sound", "bte-stargate-charge-zap", 1.0
data:extend({zap})

-- Positional sounds, from resources/audio/generate.py.
for _, name in pairs({"open", "close", "depart", "arrive", "car-in", "car-out"}) do
  data:extend({{
    type = "sound",
    name = "bte-stargate-" .. name,
    filename = "__bte-stargate__/resources/audio/stargate-" .. name .. ".ogg",
    volume = 0.8,
    audible_distance_modifier = 1.5
  }})
end
