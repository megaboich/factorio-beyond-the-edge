-- Pictures, light, map markers, and sounds for a gate with initialized geometry.
-- Gate advances the connection and handles damage and collisions before and after this update.
local Visuals = {}

local RING_Z = 2
-- The kawoosh's length (prototypes/entities.lua): 48 frames at 4 ticks each.
local VEIL_FORM_TICKS = 192
local BODY = "bte-stargate-body"
-- The status lamps: cyan ready or open, red alarm, and yellow while the gate starts up. entity.color
-- tints the white sheets of the body, the top, and the devices, and turns to a new color over LAMP_FADE_TICKS.
local LAMP_TINTS = {cyan = {47, 210, 255}, red = {255, 42, 26}, yellow = {255, 196, 32}}
local LAMP_FADE_TICKS = 60
-- How often a fade is painted (control.lua).
Visuals.LAMP_TICKS = 5
-- The console's large screen, lit while the gate is linked (prototypes/entities.lua): green on the
-- sending gate, red on the receiving gate, and cyan on both ends of a two-way link. Any colour
-- works; entity.color tints the white sheet at runtime.
local CONSOLE = "bte-stargate-console"
local CONSOLE_TINTS = {sending = {0.25, 1, 0.3}, receiving = {1, 0.16, 0.1}, duplex = {0.18, 0.82, 1}}
local CONSOLE_CODES = {sending = 1, receiving = 2, duplex = 3}
-- The small screen, blinking orange while something is on its way here.
local CONSOLE_INCOMING = "bte-stargate-console-incoming"
-- The strip: the bank's charge, longer and from red over yellow to green as it fills. One variation
-- per step (prototypes/entities.lua). Only a full bank, which can open the gate, lights the last step.
local CONSOLE_CHARGE = "bte-stargate-console-charge"
local CHARGE_STEPS = 20
local CHARGE_FULL = 0.999
local CHARGE_TINTS = {{1, 0.16, 0.1}, {1, 0.77, 0.12}, {0.25, 1, 0.3}}
local TOP = "bte-stargate-top"
-- The devices in the north corners, sorted with other entities by position (prototypes/entities.lua).
local DEVICES, DEVICES_Y = "bte-stargate-devices", -6.5
-- The veil's back part, under every entity, and its front part over them all (prototypes/entities.lua).
local VEIL = {veil = "bte-stargate-veil", veil_top = "bte-stargate-veil-top"}
-- The open veil's loop (prototypes/entities.lua): VEIL_FRAMES frames every VEIL_TICKS ticks, one
-- companion variation per starting frame.
local VEIL_FRAMES, VEIL_TICKS = 48, 192
-- The open veil's cyan light on its surroundings, centred where the veil's middle is drawn: the
-- ring's centre stands 2.8 tiles high on the ring's line, about 1.6 tiles up on screen.
local VEIL_LIGHT = {sprite = "utility/light_medium", scale = 5, intensity = 0.55, color = {0.2, 0.8, 1}}
local VEIL_LIGHT_UP = 1.6
-- The final three frames already show the open veil. Its surroundings must match too.
local VEIL_LIGHT_STEADY = 180

-- The closing veil (prototypes/entities.lua, veil_fade): the veil's own layers, still rippling, and
-- its light fade out together over FADE_TICKS, eased, as the film's event horizon dissolves. Kept in
-- storage.veil_fades by gate unit number and faded every tick by Visuals.fade_veils, since a closed,
-- switched-off gate is no longer polled.
local FADE_TICKS = 60

---@param id integer
local function end_fade(id)
  local fade = storage.veil_fades and storage.veil_fades[id]
  if not fade then return end
  for _, object in pairs(fade.objects) do
    if object.valid then object.destroy() end
  end
  storage.veil_fades[id] = nil
end

---@param record StargateRecord
local function stop_transition(record)
  for _, fx in pairs(record.veil_fx or {}) do
    if fx.valid then
      fx.destroy()
    end
  end
  record.veil_fx = nil
end

---@param record StargateRecord
function Visuals.remove(record)
  stop_transition(record)
  end_fade(record.unit_number or (record.entity.valid and record.entity.unit_number))
  if storage.lamp_fades and record.unit_number then storage.lamp_fades[record.unit_number] = nil end
  -- Render objects of earlier versions (lights_high) go too.
  for _, key in pairs({"body", "top", "devices", "console", "console_incoming", "console_charge", "veil", "veil_top", "veil_light", "lights",
      "lights_high", "map"}) do
    if record[key] and record[key].valid then
      record[key].destroy()
    end
  end
  record.body, record.lights, record.lights_high, record.lights_state, record.top, record.devices = nil, nil, nil, nil, nil, nil
  record.veil, record.veil_top, record.veil_light, record.map, record.console = nil, nil, nil, nil, nil
  record.console_incoming, record.console_charge, record.charge_step, record.lamps = nil, nil, nil, nil
end

-- Colors the lamps on all three pictures. Colors here are 0 to 255.
---@param record StargateRecord
---@param color number[]
local function paint_lamps(record, color)
  record.lamps.shown = color
  local tint = {color[1] / 255, color[2] / 255, color[3] / 255}
  for _, entity in pairs({record.body, record.top, record.devices}) do
    if entity.valid then entity.color = tint end
  end
end

-- Lit lamps turn to a new color over LAMP_FADE_TICKS (Visuals.fade_lamps). Dark or frozen ones have no
-- color to start from, so they light up in the new one.
---@param record StargateRecord
---@param tint string
---@param lit boolean
---@param fresh boolean? a picture was just placed and has no color yet
local function set_lamps(record, tint, lit, fresh)
  local lamps = record.lamps
  if not (lamps and lamps.lit and lit) then
    record.lamps = {tint = tint, shown = LAMP_TINTS[tint], lit = lit}
    if storage.lamp_fades then storage.lamp_fades[record.unit_number] = nil end
    paint_lamps(record, LAMP_TINTS[tint])
    return
  end
  if lamps.tint ~= tint then
    lamps.tint, lamps.from, lamps.at = tint, lamps.shown, game.tick
    storage.lamp_fades = storage.lamp_fades or {}
    storage.lamp_fades[record.unit_number] = record
  end
  if fresh then paint_lamps(record, lamps.shown) end
end

-- Ground layouts each have a lit, a frozen, and an unlit variation (prototypes/entities.lua). The top
-- and the corner devices have the same three states.
-- Open/close changes the veil alone; the wall under the fading surface never changes layer.
local LAYOUT = {single = 1, right = 2, left = 3}

---@param record StargateRecord
---@param red boolean?
---@param dark boolean?
---@param starting boolean?
local function show_body(record, red, dark, starting)
  local layout = LAYOUT[record.railway] or 0
  local state = record.frozen and 2 or dark and 3 or 1
  local variation = 3 * layout + state
  local fresh = false
  for key, name in pairs({body = BODY, top = TOP, devices = DEVICES}) do
    local entity = record[key]
    -- Earlier versions kept a render object under `top`.
    if entity and entity.valid and entity.object_name ~= "LuaEntity" then
      entity.destroy()
      entity = nil
    end
    if not (entity and entity.valid) then
      for _, old in pairs({"lights", "lights_high"}) do
        if record[old] and record[old].valid then
          record[old].destroy()
        end
        record[old] = nil
      end
      record.lights_state = nil
      local gate = record.entity
      local c = record.center
      entity = gate.surface.create_entity({
        name = name, position = {c.x, c.y + (key == "devices" and DEVICES_Y or RING_Z)}, force = gate.force,
        create_build_effect_smoke = false,
        -- The remains of what the burst destroyed stay under a hidden part until the next burst.
        preserve_ghosts_and_corpses = true
      })
      entity.destructible = false
      record[key] = entity
      fresh = true
    end
    local wanted = key == "body" and variation or state
    ---@cast entity LuaEntity
    if entity.graphics_variation ~= wanted then
      entity.graphics_variation = wanted
    end
  end
  set_lamps(record, starting and "yellow" or red and "red" or "cyan", state == 1, fresh)
end

-- What the console shows: the gate's direction while it is linked, or while a receiving veil
-- outlasts its link. A frozen gate shows its frost instead.
---@param record StargateRecord
---@return string?
local function console_state(record)
  if record.frozen then return nil end
  local link = record.link
  if link then
    if link.duplex then return "duplex" end
    return record.passive and "receiving" or "sending"
  end
  if record.receiving then return "receiving" end
end

---@param record StargateRecord
---@param state string?
---@return boolean
local function signals_arrival(record, state)
  return state ~= nil and (record.inbound or 0) > 0
end

---@param record StargateRecord
---@param key 'console'|'console_incoming'|'console_charge'
---@param name string
---@param visible boolean
---@return LuaEntity?
local function show_light(record, key, name, visible)
  local entity = record[key]
  if not visible then
    if entity and entity.valid then entity.destroy() end
    record[key] = nil
    return
  end
  if not (entity and entity.valid) then
    local c = record.center
    entity = record.entity.surface.create_entity({
      name = name, position = {c.x, c.y + RING_Z}, force = record.entity.force, create_build_effect_smoke = false,
      preserve_ghosts_and_corpses = true
    })
    entity.destructible = false
    record[key] = entity
  end
  return entity
end

---@param record StargateRecord
---@param state string?
local function show_console(record, state)
  local console = show_light(record, "console", CONSOLE, state ~= nil)
  if console then console.color = CONSOLE_TINTS[state] end
  show_light(record, "console_incoming", CONSOLE_INCOMING, signals_arrival(record, state))
  -- A lost strip is placed again by the next Visuals.show_charge.
  if not (record.console_charge and record.console_charge.valid) then record.charge_step = nil end
end

---@param step integer
---@return number[]
local function charge_tint(step)
  local t = 2 * (step - 1) / (CHARGE_STEPS - 1)
  local from, to = CHARGE_TINTS[t < 1 and 1 or 2], CHARGE_TINTS[t < 1 and 2 or 3]
  local a = t < 1 and t or t - 1
  return {from[1] + (to[1] - from[1]) * a, from[2] + (to[2] - from[2]) * a, from[3] + (to[3] - from[3]) * a}
end

-- The charge stays in view without a connection or power. A frozen gate shows its frost instead.
-- Runs for every gate every LAMP_TICKS, so it calls the engine only when the step changes.
---@param record StargateRecord
---@param share number How full the bank is, 0 to 1.
function Visuals.show_charge(record, share)
  local step = 0
  if share > 0 and not record.frozen then
    step = share >= CHARGE_FULL and CHARGE_STEPS or math.max(1, math.floor(share * CHARGE_STEPS))
  end
  if step == (record.charge_step or 0) or not record.entity.valid then return end
  record.charge_step = step
  local strip = show_light(record, "console_charge", CONSOLE_CHARGE, step > 0)
  if strip then strip.graphics_variation, strip.color = step, charge_tint(step) end
end

-- Plays the portal opening once (prototypes/entities.lua: the kawoosh's 48 frames, the last held
-- one slot, at 4 ticks each).
local KAWOOSH = {frames = 49, ticks = 196}
---@param record StargateRecord
local function play_kawoosh(record)
  stop_transition(record)
  end_fade(record.unit_number)
  local speed = KAWOOSH.frames / KAWOOSH.ticks
  -- Not the building itself: the animation would end with it if another mod replaced it.
  local position = record.entity.position
  ---@param part string
  ---@param layer string
  ---@return LuaRenderObject
  local function draw(part, layer)
    return rendering.draw_animation({
      animation = "bte-stargate-" .. part, target = position, surface = record.entity.surface,
      render_layer = layer, animation_speed = speed,
      -- Starts on the first frame whatever the tick.
      animation_offset = (KAWOOSH.frames - (game.tick * speed) % KAWOOSH.frames) % KAWOOSH.frames,
      time_to_live = KAWOOSH.ticks
    })
  end
  -- Match the veil companions on both sides of the upper arch. Even a narrow overlap of
  -- the back light on the arch leaves a visible seam when the companions take over.
  record.veil_fx = {draw("kawoosh-back", "lower-object-above-shadow"), draw("kawoosh", "elevated-higher-object")}
end

-- Hands the veil to a fade as the gate closes: a copy of each companion on its layer, showing the
-- same loop frame, and the veil's light. A gate that closes while still forming fades its kawoosh.
---@param record StargateRecord
local function start_fade(record)
  local id = record.unit_number
  end_fade(id)
  local objects = {}
  for _, fx in pairs(record.veil_fx or {}) do
    if fx.valid then
      objects[#objects + 1] = fx
    end
  end
  record.veil_fx = nil
  local speed = VEIL_FRAMES / VEIL_TICKS
  for key, layer in pairs({veil = "lower-object-above-shadow", veil_top = "elevated-higher-object"}) do
    local companion = record[key]
    if companion and companion.valid then
      -- The companion's variation v shows loop frame (tick * speed - (v - 1)) mod VEIL_FRAMES.
      objects[#objects + 1] = rendering.draw_animation({
        animation = "bte-stargate-veil-fade-" .. (key == "veil" and "back" or "front"),
        target = companion.position, surface = companion.surface, render_layer = layer, animation_speed = speed,
        animation_offset = (VEIL_FRAMES - (companion.graphics_variation - 1)) % VEIL_FRAMES
      })
    end
  end
  local light = record.veil_light
  record.veil_light = nil
  if light and light.valid then objects[#objects + 1] = light end
  if #objects == 0 then return end
  storage.veil_fades = storage.veil_fades or {}
  storage.veil_fades[id] = {objects = objects, from = game.tick, intensity = light and light.valid and light.intensity or 0}
end

-- Both directions use the same veil. A settled receiving veil has no departure permission.
---@param record StargateRecord
---@return boolean?
local function settled(record)
  return record.open or record.receiving == "steady"
end

---@param record StargateRecord
---@param was_visible boolean?
---@param visible boolean?
local function show_veil(record, was_visible, visible)
  if visible and not was_visible then
    play_kawoosh(record)
  elseif was_visible and not visible then
    start_fade(record)
  end
  for key, name in pairs(VEIL) do
    local entity = record[key]
    if settled(record) and game.tick >= (record.veil_from or 0) and not (entity and entity.valid) then
      local gate = record.entity
      local c = record.center
      entity = gate.surface.create_entity({
        name = name, position = {c.x, c.y + RING_Z}, force = gate.force, create_build_effect_smoke = false,
        preserve_ghosts_and_corpses = true
      })
      entity.destructible = false
      -- The variation whose loop shows its first frame now (its frame is the tick's, at
      -- VEIL_FRAMES / VEIL_TICKS a tick), which the opening's last frame leads into; the opening
      -- itself stops here, so the two never overlap.
      entity.graphics_variation = math.floor(game.tick * VEIL_FRAMES / VEIL_TICKS) % VEIL_FRAMES + 1
      record[key] = entity
      stop_transition(record)
    elseif not settled(record) and entity then
      if entity.valid then
        entity.destroy()
      end
      record[key] = nil
    end
  end
end

---@param t number
---@return number
local function smoothstep(t) return t * t * (3 - 2 * t) end

-- Every tick while a veil is fading (control.lua).
function Visuals.fade_veils()
  local now = game.tick
  for id, fade in pairs(storage.veil_fades) do
    local t = (now - fade.from) / FADE_TICKS
    if t >= 1 then
      end_fade(id)
    else
      local a = 1 - smoothstep(t)
      for _, object in pairs(fade.objects) do
        if object.valid then
          if object.type == "light" then
            object.intensity = fade.intensity * a
          else
            object.color = {a, a, a, a}
          end
        end
      end
    end
  end
end

-- Every LAMP_TICKS while a gate's lamps change color (control.lua).
function Visuals.fade_lamps()
  local now = game.tick
  for id, record in pairs(storage.lamp_fades) do
    local lamps = record.lamps
    local t = math.min(1, (now - lamps.at) / LAMP_FADE_TICKS)
    local a, from, to = smoothstep(t), lamps.from, LAMP_TINTS[lamps.tint]
    local b = 1 - a
    paint_lamps(record, {from[1] * b + to[1] * a, from[2] * b + to[2] * a, from[3] * b + to[3] * a})
    if t == 1 then storage.lamp_fades[id] = nil end
  end
end

-- Crest as the aperture fills, then ease into the steady cyan pool.
---@param settles_at integer?
---@param now integer
---@return number
local function veil_intensity(settles_at, now)
  if not settles_at then return VEIL_LIGHT.intensity end
  local t = math.max(0, math.min(VEIL_LIGHT_STEADY, VEIL_FORM_TICKS - (settles_at - now)))
  local crest, peak = 0.8 * VEIL_FORM_TICKS, 0.70
  if t <= crest then return peak * smoothstep(t / crest) end
  return peak + (VEIL_LIGHT.intensity - peak) * smoothstep((t - crest) / (VEIL_LIGHT_STEADY - crest))
end

---@param record StargateRecord
---@param now integer
local function veil_glow(record, now)
  local light = record.veil_light
  if record.veil_from or settled(record) then
    local intensity = veil_intensity(record.veil_from, now)
    if light and light.valid then
      light.intensity = intensity
      return
    end
    local c = record.center
    record.veil_light = rendering.draw_light({sprite = VEIL_LIGHT.sprite, scale = VEIL_LIGHT.scale,
      intensity = intensity, color = VEIL_LIGHT.color, surface = record.entity.surface,
      target = {c.x, c.y + RING_Z - VEIL_LIGHT_UP}})
  elseif light then
    if light.valid then
      light.destroy()
    end
    record.veil_light = nil
  end
end

-- The gate's picture on the map: the icon's model over its 14x14 footprint (256 px at 32 px a tile
-- is 8 tiles, so scale 1.75), with the veil while open. Map view shows no entity sprites. On the
-- lowest layer, so the station's train stop icon stays on top (the default `arrow` layer covered it).
local MAP_SCALE = 14 / 8
---@param record StargateRecord
local function show_map(record)
  local sprite = settled(record) and "bte-stargate-map-open" or "bte-stargate-map"
  local map = record.map
  if not (map and map.valid) then
    record.map = rendering.draw_sprite({sprite = sprite, target = record.center, surface = record.entity.surface,
      x_scale = MAP_SCALE, y_scale = MAP_SCALE, render_mode = "chart", render_layer = "zero"})
  else
    if map.sprite ~= sprite then
      map.sprite = sprite
    end
    -- Gates drawn before the layer was set.
    if map.render_layer ~= "zero" then
      map.render_layer = "zero"
    end
  end
end

-- On the first tick of charging an idle bank has no delivery yet. Wait before darkening the lamps.
local STARVED_TICKS = 6
local SHOWN_RAILWAY = {single = 8, right = 16, left = 24}

-- Quick updates refresh the companions only when their state changes. The forming veil's
-- illumination changes every tick. A full refresh also checks the physical barriers.
---@param record StargateRecord
---@param now integer
---@param quick boolean?
---@param was_visible boolean
---@param red boolean?
---@param starting boolean
---@param charging boolean?
---@return boolean changed
function Visuals.update(record, now, quick, was_visible, red, starting, charging)
  local frozen, steady = record.frozen, settled(record)
  record.starved_from = red and record.bank.received == 0 and (record.starved_from or now) or nil
  local dark = not frozen and not steady and not starting
    and (record.offgrid or (record.starved_from ~= nil and now - record.starved_from >= STARVED_TICKS))
  local console = console_state(record)
  -- Run the machine's hum continuously. Only record.open allows passage and draws upkeep.
  local working = charging or starting or steady
  -- Everything the gate shows and plays, packed so the 3-tick poll allocates no strings.
  local shown = (SHOWN_RAILWAY[record.railway] or 0) + (red and 4 or 0) + (steady and 2 or 0)
    + (record.veil_from and 1 or 0) + (frozen and 32 or 0) + (dark and 64 or 0) + (starting and 128 or 0)
    + (working and 256 or 0) + (record.receiving and 512 or 0)
    + 1024 * (CONSOLE_CODES[console] or 0)
    + (signals_arrival(record, console) and 4096 or 0)
  if quick and shown == record.shown then
    if record.veil_from then veil_glow(record, now) end
    return false
  end
  record.shown = shown
  local disabled = not working
  if record.entity.disabled_by_script ~= disabled then record.entity.disabled_by_script = disabled end
  show_body(record, red, dark, starting)
  show_console(record, console)
  local visible = steady or record.veil_from ~= nil
  show_veil(record, was_visible, visible)
  veil_glow(record, now)
  show_map(record)
  if visible ~= was_visible then
    local c = record.center
    record.surface.play_sound({path = visible and "bte-stargate-open" or "bte-stargate-close", position = c})
  end
  return true
end

Visuals.RING_Z = RING_Z
Visuals.VEIL_FORM_TICKS = VEIL_FORM_TICKS
Visuals.FADE_TICKS = FADE_TICKS
Visuals.settled = settled

return Visuals
