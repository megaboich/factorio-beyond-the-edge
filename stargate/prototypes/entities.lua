-- The gate in three forms, all 14x14 on one footprint so each replaces the last in place
-- (scripts/construction.lua):
--   bte-stargate-construction-site   a chest the player fills with the bill of materials
--   bte-stargate-assembling          the gate going up over a minute, through one picture per stage
--   bte-stargate                     the finished gate; cannot be mined or deconstructed, only destroyed
-- Sprites are rendered by tools/sprites (models/stargate*.js): main, shadow, and additive glow-lights,
-- and for the finished gate the animated veil shown while the portal is open.
--
-- The finished gate is an assembling machine running a hidden recipe with no ingredients or results
-- (prototypes/recipes.lua) on a void energy source. The machine provides the circuit connectors.
-- scripts/gate.lua runs it from charging through travel. Its power is a hidden
-- companion, bte-stargate-capacitor: an electric energy interface over the same footprint whose
-- buffer must be full before the gate opens and which draws the open portal's upkeep. Its building
-- and status lights are another companion, bte-stargate-body (lights in any color, set at runtime),
-- and the open portal's veil two more (bte-stargate-veil, bte-stargate-veil-top).
local construction = require("prototypes.construction")

local site_sprites = "__bte-stargate__/graphics/entity/construction-site/construction-site-"
local assembling_sprites = "__bte-stargate__/graphics/entity/assembling/assembling-"
local gate_sprites = "__bte-stargate__/graphics/entity/stargate/stargate-"

-- The building's centre is one tile south-east of its origin (see `footprint`), so its sprites are too.
-- Registration of the original portal sheets against the remodeled emitter lip,
-- in tiles (six pixels at 64 px/tile). Rail and physical transit anchors stay fixed.
local VEIL_DY = 6 / 64
---@param path string
---@param options Animation
---@param dy number?
---@return Animation
local function sprite(path, options, dy)
  options.scale = options.scale or 0.5
  options.priority = "high"
  options.shift = {1, 1 + (dy or 0)}
  return util.sprite_load(path, options)
end

---@param path string
---@param glow boolean?
---@return Sprite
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

---@generic T: EntityPrototype
---@return T
---@param properties T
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
    -- No frozen icon: the frost on the gate says it.
    alert_icon_scale = 0,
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
    -- One steady loop from charging through the open veil. Ignition plays over it.
    working_sound = {
      sound = {filename = "__bte-stargate__/resources/audio/stargate-hum.ogg", volume = 0.8},
      fade_in_ticks = 0,
      fade_out_ticks = 0,
      audible_distance_modifier = 1.5,
      max_sounds_per_prototype = 3
    },
    -- The ground-layer companion owns the layout; the machine itself casts only the shadow.
    graphics_set = {animation = {layers = {sprite(gate_sprites .. "shadow", {draw_as_shadow = true})}}}
  })
})

-- Invisible blocks over the gate's machinery, placed by scripts/gate.lua: the west and east strips
-- (capacitor banks, towers, housings, and the ring's sides), the control cabinet at the front left, and
-- the capacitor rack at the front right. Only a receiving veil blocks the central passage.
--
-- They sit on their own collision layer, which data-final-fixes.lua adds to ground characters,
-- spidertron and pentapod legs, cars and tanks, and ground units (prototypes that collide on
-- `player`), keeping a dedicated layer off player ghosts, buildings, and modded flying vehicles.
---@param name string
---@param half_width number
---@param half_depth number
---@return SimpleEntityWithOwnerPrototype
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
  barrier("bte-stargate-rack-block", 0.8, 1.3),
  -- The full portal trigger, from one tower to the other. Trains do not use this layer.
  barrier("bte-stargate-receive-block", 3, 1.25)
})

-- Keep the existing ring anchor so all companion sheets use the same shift. Only the arch
-- draws above travellers; neither the body nor the veil sorts against them by position. The devices
-- in the north corners do: they rise above the platform's edge, so they stand at their own place,
-- DEVICES tiles north of the centre (the same number in scripts/gate_visuals.lua), hiding what is behind them.
local BODY = 2
local DEVICES = 6.5
---@param name string
---@param options Sprite?
---@return Sprite
local function part(name, options)
  options = options or {}
  options.scale, options.priority, options.shift = 0.5, "high", {0, -BODY}
  return util.sprite_load(gate_sprites .. name, options)
end

-- White status lamps. scripts/gate_visuals.lua sets their color (entity.color) and fades it between states.
---@param name string
---@return Sprite
local function lamps(name)
  return part(name, {blend_mode = "additive", draw_as_glow = true, apply_runtime_tint = true})
end

-- The console's three lights, each cut from its white sheet and dark unless its companion is placed
-- (scripts/gate_visuals.lua): the large screen shows the gate's role, the small one blinks while
-- something is on its way here, and the strip shows the charge.
local CONSOLE_LIGHTS = {
  role = {x = 0, y = 0, width = 37, height = 38},
  incoming = {x = 37, y = 3, width = 20, height = 27},
  charge = {x = 10, y = 57, width = 45, height = 9}
}
-- The small screen's color and how long it stays on and off. Its second frame is the empty part of
-- the sheet below it.
local INCOMING_TINT = {1, 0.5, 0.05}
local INCOMING_TICKS = 30
-- The strip fills from the left in this many steps, one variation each (the same number in
-- scripts/gate_visuals.lua).
local CHARGE_STEPS = 20
---@param name 'role'|'incoming'|'charge'
---@param options Animation|Sprite
---@param share number? How much of the light's width to draw, from the left.
---@return Animation|Sprite
local function console_light(name, options, share)
  local sheet, piece = require(gate_sprites .. "console"), CONSOLE_LIGHTS[name]
  local width = math.ceil(piece.width * (share or 1))
  options.filename = gate_sprites .. "console.png"
  options.x, options.y, options.width, options.height = piece.x, piece.y, width, piece.height
  options.scale, options.priority, options.draw_as_glow = 0.5, "high", true
  options.shift = {sheet.shift[1] + (piece.x + (width - sheet.width) / 2) / 64,
    sheet.shift[2] - BODY + (piece.y + (piece.height - sheet.height) / 2) / 64}
  return options
end

-- A layout's lamp and lock light (tools/sprites/stargate-lamps-bake.mjs): the lamps every layout
-- shows, plus the pieces its tracks leave uncovered, and the locks, the lower ones hidden under two
-- tracks. Each is one additive layer, the lamps white as in `lamps`.
local lanes = require(gate_sprites .. "glow-lights-lanes")
local LANE_PIECES = {[""] = {"centre", "sides", "both"}, ["-single"] = {"sides"}, ["-double"] = {"centre"}}
-- The upper pair of locks: the top rows of glow-locks.png, all two tracks leave in view.
local UPPER_LOCKS = 30
---@param suffix string
---@return Sprite[]
local function glows(suffix)
  local layers = {lamps("glow-lights")}
  for _, name in ipairs(LANE_PIECES[suffix]) do
    local piece = lanes[name]
    layers[#layers + 1] = {
      filename = gate_sprites .. "glow-lights-lanes.png", x = piece.x, y = piece.y, width = piece.width,
      height = piece.height, shift = {piece.shift[1], piece.shift[2] - BODY}, scale = 0.5, priority = "high",
      blend_mode = "additive", draw_as_glow = true, apply_runtime_tint = true
    }
  end
  local locks = part("glow-locks", {blend_mode = "additive", draw_as_glow = true})
  if suffix == "-double" then
    locks.shift[2] = locks.shift[2] + (UPPER_LOCKS - locks.height) / 2 / 64
    locks.height = UPPER_LOCKS
  end
  layers[#layers + 1] = locks
  return layers
end

---@param name string
---@param render_layer RenderLayer
---@param picture 'main'|'top'|'devices'|'console'|'incoming'|'charge'|'back'|'front'
---@return SimpleEntityWithOwnerPrototype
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
    -- Both double-track layouts add only their small direction arrows, including while frozen.
    -- Every layout is the plain gate with the one track strip drawn on each lane: the centre one,
    -- or 2 tiles either side for two tracks. Rails do not freeze, so the frozen gate uses it too.
    ---@param suffix string
    ---@return Sprite[]
    local function tracks(suffix)
      local layers = {}
      for _, dx in ipairs(suffix == "-single" and {0} or suffix == "-double" and {-2, 2} or {}) do
        local track = part("track")
        track.shift[1] = track.shift[1] + dx
        layers[#layers + 1] = track
      end
      return layers
    end
    ---@param name string
    ---@param ... Sprite
    ---@return Sprite[]
    local function ground(name, ...)
      local layers = {part("main")}
      for _, layer in ipairs(tracks(name:sub(5))) do layers[#layers + 1] = layer end
      for _, layer in ipairs({...}) do layers[#layers + 1] = layer end
      return layers
    end
    -- Three pictures per layout: lit, frozen, and unlit (no power reaches the gate). The unlit one is
    -- the base sheets alone, whose lenses are already dark and matte.
    entity.pictures = {}
    for _, layout in ipairs({{"main"}, {"main-single"}, {"main-double", "chevrons-right"}, {"main-double", "chevrons-left"}}) do
      local suffix = layout[1]:sub(5)
      local frozen = {part("frost")}
      for _, layer in ipairs(tracks(suffix)) do frozen[#frozen + 1] = layer end
      for _, layers in ipairs({ground(layout[1], table.unpack(glows(suffix))), frozen, ground(layout[1])}) do
        if layout[2] then layers[#layers + 1] = part(layout[2]) end
        entity.pictures[#entity.pictures + 1] = {layers = layers}
      end
    end
  elseif picture == "devices" then
    -- The same pixels as in the base below (tools/sprites/stargate-devices-bake.mjs), in the same
    -- three states as the top.
    ---@param layer Sprite
    ---@return Sprite
    local function device(layer)
      layer.shift[2] = layer.shift[2] + BODY + DEVICES
      return layer
    end
    entity.collision_box = {{-7, DEVICES - 7}, {7, DEVICES - 4}}
    entity.drawing_box_vertical_extension = 2
    entity.pictures = {{layers = {device(part("devices")), device(lamps("glow-lights-devices"))}},
      {layers = {device(part("devices-frozen"))}}, {layers = {device(part("devices"))}}}
  elseif picture == "console" then
    -- Placed only while the gate is linked, in the color of its role (entity.color).
    entity.picture = console_light("role", {apply_runtime_tint = true})
  elseif picture == "incoming" then
    entity.animations = {console_light("incoming", {line_length = 1, frame_count = 2,
      animation_speed = 1 / INCOMING_TICKS, tint = INCOMING_TINT})}
  elseif picture == "charge" then
    entity.pictures = {}
    for step = 1, CHARGE_STEPS do
      entity.pictures[step] = console_light("charge", {apply_runtime_tint = true}, step / CHARGE_STEPS)
    end
  elseif picture == "top" then
    local locks = part("glow-locks-high", {blend_mode = "additive", draw_as_glow = true})
    entity.pictures = {{layers = {part("top"), lamps("glow-lights-high"), locks}}, {layers = {part("top-frozen")}},
      {layers = {part("top")}}}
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
-- veil has no seam. scripts/gate_visuals.lua places both only while the portal is open.
data:extend({
  companion("bte-stargate-body", "floor-mechanics", "main"),
  companion("bte-stargate-console", "lower-object", "console"),
  companion("bte-stargate-console-incoming", "lower-object", "incoming"),
  companion("bte-stargate-console-charge", "lower-object", "charge"),
  companion("bte-stargate-devices", "object", "devices"),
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

-- The open veil as two plain animations, its light additive over its cover as in the companions
-- above, for scripts/gate_visuals.lua to fade out as the gate closes. They use the same sheets, so the closing
-- adds no pictures. The script syncs their frame with the companion they replace.
---@param side string
---@return AnimationPrototype
local function veil_fade(side)
  local still = {}
  for frame = 1, VEIL_FRAMES do still[frame] = 1 end
  local options = {scale = 0.5, priority = "high", shift = {0, -BODY + VEIL_DY}, draw_as_glow = true}
  return {type = "animation", name = "bte-stargate-veil-fade-" .. side, layers = {
    util.sprite_load(gate_sprites .. "cover-veil-" .. side, util.merge({options, {frame_count = 1, frame_sequence = still}})),
    util.sprite_load(gate_sprites .. "glow-veil-" .. side,
      util.merge({options, {scale = 1, frame_count = VEIL_FRAMES, blend_mode = "additive"}}))
  }}
end

-- The burst lasts one veil loop at 4 ticks per frame. Hold the last frame one extra slot
-- to cover the gate's 3-tick update. The shorter veil sheets start with a blank frame
-- that repeats until the mist begins to clear (tools/sprites/kawoosh-bake.mjs).
---@param count integer
---@return integer[]
local function opening_sequence(count)
  local sequence = {}
  for frame = 1, VEIL_FRAMES + 1 do
    sequence[frame] = math.max(1, math.min(frame, VEIL_FRAMES) - (VEIL_FRAMES - count))
  end
  return sequence
end
local burst = require(gate_sprites .. "kawoosh")
local back, front = {}, {}
-- Keep the mist in front of the arch so its steam can drift over the rim. It stores half
-- its light. Reuse the texture to add the rest without hiding the track.
for _, blend in ipairs({"normal", "additive"}) do
  front[#front + 1] = sprite(gate_sprites .. "kawoosh", {
    scale = burst.scale, frame_count = VEIL_FRAMES, frame_sequence = opening_sequence(VEIL_FRAMES),
    blend_mode = blend, draw_as_glow = true
  }, VEIL_DY)
end
-- Preserve the live veil's order, resolution and registration. Baking the lights into
-- a normal sprite would make the track disappear, then pop back when the gate opens.
for _, side in ipairs({"back", "front"}) do
  local layers = side == "back" and back or front
  for _, kind in ipairs({"cover", "glow"}) do
    local sheet = kind .. "-veil-" .. side
    local layer = sprite(gate_sprites .. sheet, {
      scale = kind == "glow" and 1 or burst.cover_scale, blend_mode = kind == "glow" and "additive" or "normal",
      frame_count = burst.veil_frames, frame_sequence = opening_sequence(burst.veil_frames), draw_as_glow = true
    }, VEIL_DY)
    layer.filename = gate_sprites .. "kawoosh-" .. sheet .. ".png"
    layer.line_length = burst.veil_columns
    -- The covers are baked smaller than the live ones (kawoosh-bake.mjs), so they need their own size.
    local size = burst["cover_veil_" .. side]
    if kind == "cover" then layer.width, layer.height = size[1], size[2] end
    layers[#layers + 1] = layer
  end
end
data:extend({veil_fade("back"), veil_fade("front"),
  {type = "animation", name = "bte-stargate-kawoosh-back", layers = back},
  {type = "animation", name = "bte-stargate-kawoosh", layers = front}
})

-- The light a traveller casts as it crosses the veil, drawn by scripts/transfer.lua at the size of the
-- traveller (graphics/glow/generate.py, 32 pixels a tile): tall for a person, round for the rest.
for _, shape in pairs({{"tall", 64, 128}, {"round", 128, 128}}) do
  data:extend({{
    type = "sprite",
    name = "bte-stargate-traveller-" .. shape[1],
    filename = "__bte-stargate__/graphics/glow/traveller-" .. shape[1] .. ".png",
    width = shape[2],
    height = shape[3],
    flags = {"light"}
  }})
end

-- One train carriage passing the veil (models/stargate.js, glow-splash): SPLASH_FRAMES frames at four
-- ticks each (half-res, drawn at scale 1), drawn once at the carriage's lane by scripts/railway.lua.
local SPLASH_FRAMES = 16
local splash = sprite(gate_sprites .. "glow-splash", {
  scale = 1,
  frame_count = SPLASH_FRAMES,
  blend_mode = "additive",
  draw_as_glow = true
}, VEIL_DY)
---@class GateSplash : Animation, AnimationPrototype
---@cast splash GateSplash
splash.type = "animation"
splash.name = "bte-stargate-splash"
-- The train's column is clipped to the veil. Travellers need a centred radial flash that can
-- follow the outline of their light even at the edge of the portal (graphics/glow/generate.py).
data:extend({splash, {
  type = "animation",
  name = "bte-stargate-traveller-splash",
  filename = "__bte-stargate__/graphics/glow/traveller-splash.png",
  width = 128,
  height = 128,
  frame_count = 12,
  blend_mode = "additive",
  draw_as_glow = true
}})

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
      output_flow_limit = "0W",
      -- No power icons: the unlit gate and its window say it.
      render_no_network_icon = false,
      render_no_power_icon = false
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
    data = {capacity = 10e9, upkeep = 1e9, charge_rate = 1e9, refill = 200e6, discharge_ticks = 60,
      receive_hold_ticks = 180}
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
-- Base supplies a single sound definition. This copy becomes a named sound.
---@cast zap SoundPrototype
zap.type, zap.name, zap.volume = "sound", "bte-stargate-charge-zap", 1.0
data:extend({zap})

-- Gate activation and shutdown, from resources/audio/generate.py.
for _, name in pairs({"open", "close"}) do
  data:extend({{
    type = "sound",
    name = "bte-stargate-" .. name,
    filename = "__bte-stargate__/resources/audio/stargate-" .. name .. ".ogg",
    -- The short closing hiss stands out more than the opening rush at equal gain.
    volume = name == "close" and 0.64 or 0.8,
    audible_distance_modifier = 1.5
  }})
end

-- Crossing sounds, processed from CC0 Freesound recordings (docs/dev/generated-assets.md).
-- The engine picks one variation at random each time it plays.
---@param prefix string
---@param count integer
---@param volume number
---@return SoundDefinition[]
local function variations(prefix, count, volume)
  local list = {}
  for i = 1, count do
    list[i] = {filename = "__bte-stargate__/resources/audio/" .. prefix .. "-" .. i .. ".ogg", volume = volume}
  end
  return list
end
data:extend({
  {type = "sound", name = "bte-stargate-person", variations = variations("stargate-person", 6, 0.8), audible_distance_modifier = 1.5},
  -- The whoosh of each train carriage, and the one of characters, vehicles, and creatures. Carriages add up, above all
  -- when two trains cross, so each is only 2 dB louder than a traveler.
  {type = "sound", name = "bte-stargate-wagon", variations = variations("stargate-wagon", 6, 0.49), audible_distance_modifier = 1.5},
  {type = "sound", name = "bte-stargate-traveller", variations = variations("stargate-traveller", 6, 0.39), audible_distance_modifier = 1.5},
  {type = "sound", name = "bte-stargate-vehicle", filename = "__bte-stargate__/resources/audio/stargate-vehicle.ogg",
    volume = 0.8, audible_distance_modifier = 1.5},
  {type = "sound", name = "bte-stargate-train-body", filename = "__bte-stargate__/resources/audio/stargate-train-body.ogg",
    volume = 0.8, audible_distance_modifier = 1.5},
  -- The first loop fades in over the body's last 0.4 s. It replays every second while carriages
  -- are still passing (scripts/railway.lua), so the last loop fades as the train clears the gate.
  {type = "sound", name = "bte-stargate-train-body-loop", filename = "__bte-stargate__/resources/audio/stargate-train-body-loop.ogg",
    volume = 0.8, audible_distance_modifier = 1.5},
})
