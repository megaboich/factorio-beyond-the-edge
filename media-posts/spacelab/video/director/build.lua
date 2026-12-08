-- Builds the isolated demo scenes on a new, paused space platform orbiting Nauvis: each scene is
-- one small island of foundation with infinity chests and pipes feeding the machines, and full
-- output belts that show what they make. Positions of the scenes are in B.at.
local B = {}

-- Each scene has its own platform, parked over a different place, so the background changes.
B.at = {
  gf = {60.5, 0.5, "gleba"},              -- one Growth Facility hatching biter eggs
  gf3 = {60.5, 40.5, "nauvis"},           -- three Growth Facilities: pentapod eggs, Yumako, Jellynut
  syn = {60, 80, "vulcanus"},             -- Shattered Synthesis crusher with three output belts
  grid = {40, 110, "fulgora"},            -- six crushers: Stone-Focused and Flurolite-Focused
  cond = {60.5, 150.5, "aquilo"},         -- Lithium-Focused condensation
  cryo2 = {60.5, 190.5, "nauvis"},        -- Fluorine-Focused condensation and Ammonia Extraction
  safe = {60.5, 230.5, "vulcanus"},       -- a vanilla crusher, an unset one (recipe picker), a Space Lab one
}
B.order = {"gf", "gf3", "syn", "grid", "cond", "cryo2", "safe"}

local surf, force

local function ent(name, x, y, dir, extra)
  local spec = {name = name, position = {x, y}, direction = dir, force = force, create_build_effect_smoke = false}
  for k, v in pairs(extra or {}) do spec[k] = v end
  local e = surf.create_entity(spec)
  assert(e, "cannot place " .. name .. " at " .. x .. "," .. y)
  return e
end

local function tiles(x1, y1, x2, y2)
  local t = {}
  for x = math.floor(x1), math.ceil(x2) - 1 do
    for y = math.floor(y1), math.ceil(y2) - 1 do
      t[#t + 1] = {name = "space-platform-foundation", position = {x, y}}
    end
  end
  surf.set_tiles(t)
end

local D = defines.direction
local OPP = {[D.north] = D.south, [D.south] = D.north, [D.east] = D.west, [D.west] = D.east}

-- An inserter that drops toward `to` (an inserter's direction points at its pickup side).
local function ins(name, x, y, to)
  local e = ent(name, x, y, OPP[to])
  return e
end

local function source(x, y, items)
  local e = ent("infinity-chest", x, y)
  for i, it in ipairs(items) do
    e.set_infinity_container_filter(i, {name = it[1], count = it[2], mode = "exactly"})
  end
  return e
end

local function sink(x, y)
  local e = ent("infinity-chest", x, y)
  e.remove_unfiltered_items = true
  return e
end

-- A straight belt from (x, y), n tiles toward dir.
local function belt(x, y, n, dir)
  local dx = (dir == D.east and 1) or (dir == D.west and -1) or 0
  local dy = (dir == D.south and 1) or (dir == D.north and -1) or 0
  local list = {}
  for k = 0, n - 1 do
    list[#list + 1] = ent("express-transport-belt", x + dx * k, y + dy * k, dir)
  end
  return list
end

-- Fills both lanes of every belt tile, cycling through `seq` (item names).
local function fill(belts, seq)
  local k = 0
  for _, b in ipairs(belts) do
    for line = 1, 2 do
      local tl = b.get_transport_line(line)
      for p = 0, 3 do
        local pos = p * 0.25 + 0.125
        if tl.can_insert_at(pos) then
          k = k % #seq + 1
          tl.insert_at(pos, {name = seq[k], count = 1})
        end
      end
    end
  end
end

-- An output belt whose end inserter only takes an item when the machine's output inserter is
-- waiting to drop one: the belt stays full and moves one step each time something is made.
local function drained(src, belts, x, y, dir)
  local e = ins("fast-inserter", x, y, dir)
  local dx = (dir == D.east and 1) or (dir == D.west and -1) or 0
  local dy = (dir == D.south and 1) or (dir == D.north and -1) or 0
  sink(x + dx, y + dy)
  e.inserter_stack_size_override = 1
  e.disabled_by_script = true
  storage.drains[#storage.drains + 1] = {src = src, sink = e}
end

local function filtered(e, items)
  e.use_filters = true
  e.inserter_filter_mode = "whitelist"
  for i, n in ipairs(items) do e.set_filter(i, n) end
end

-- Substations are replaced by one invisible pole per scene (data.lua).
local function power() end

-- Feeds every fluid input of a machine with an infinity pipe at the end of a short pipe, and
-- drains every fluid output the same way. `side(a, b)` prefers connection a over b; without it
-- every connection is used (a Cryogenic Plant only takes fluid through some of the ones it lists).
local FLUID_TEMP = {steam = 165}
local function plumb(e, len, side)
  for i = 1, e.fluids_count do
    local f = e.get_fluid_filter(i)
    if f then
      local conns = {}
      for _, c in pairs(e.get_fluid_box_pipe_connections(i)) do
        if not side then
          conns[#conns + 1] = c
        elseif not conns[1] or side(c, conns[1]) then
          conns[1] = c
        end
      end
      for _, c in ipairs(conns) do
        local dx, dy = c.target_position.x - c.position.x, c.target_position.y - c.position.y
        for k = 0, len - 1 do
          ent("pipe", c.target_position.x + dx * k, c.target_position.y + dy * k)
        end
        local p = ent("infinity-pipe", c.target_position.x + dx * len, c.target_position.y + dy * len)
        local input = c.flow_direction ~= "output"
        local filter = {name = f.name, percentage = input and 1 or 0, mode = "exactly",
          temperature = input and FLUID_TEMP[f.name] or nil}
        p.set_infinity_pipe_filter(filter)
        storage.pipes[#storage.pipes + 1] = {p, filter}
        log(string.format("DIRECTOR plumb %s box %d %s at %.1f,%.1f", e.name, i, f.name, p.position.x, p.position.y))
      end
    end
  end
end

local function west(c, best) return c.target_position.x < best.target_position.x end

local GF_FEED = {{"nutrients", 100}, {"bioflux", 10}, {"calcite", 10}, {"carbon", 20}}

local function growth_facility(x, y, recipe, seed, pipes)
  local e = ent("bte-growth-facility", x, y, nil, {recipe = recipe})
  if pipes then plumb(e, pipes, west) end
  local feed = {table.unpack(GF_FEED)}
  feed[#feed + 1] = {seed, 2}
  source(x, y - 6, feed)
  ins("fast-inserter", x, y - 5, D.south)
  return e
end

local function crusher(x, y, recipe)
  local e = ent("crusher", x, y, nil, {recipe = recipe})
  local bb = e.bounding_box
  return e, math.floor(bb.left_top.x + 0.5), math.floor(bb.left_top.y + 0.5),
    math.floor(bb.right_bottom.x + 0.5), math.floor(bb.right_bottom.y + 0.5)
end

-- Scenes ----------------------------------------------------------------------------------------

local function scene_gf()
  local x, y = B.at.gf[1], B.at.gf[2]
  tiles(x - 10, y - 9, x + 14, y + 9)
  local gf = growth_facility(x, y, "bte-biter-egg-incubation", "biter-egg", 3)
  local out = ins("fast-inserter", x, y + 5, D.south)
  local b = belt(x, y + 6, 9, D.east)
  fill(b, {"biter-egg"})
  drained(out, b, x + 9, y + 6, D.east)
  power(math.floor(x) - 7, math.floor(y) - 7)
  power(math.floor(x) + 8, math.floor(y) - 4)
  power(math.floor(x) + 8, math.floor(y) + 4)
  return gf
end

local function scene_gf3()
  local x, y = B.at.gf3[1], B.at.gf3[2]
  tiles(x - 21, y - 9, x + 20, y + 9)
  local list = {{"bte-pentapod-egg-incubation", "pentapod-egg", "pentapod-egg"},
    {"bte-yumako-cultivation", "yumako-seed", "yumako"}, {"bte-jellynut-cultivation", "jellynut-seed", "jellynut"}}
  for i, r in ipairs(list) do
    local gx = x + (i - 2) * 11
    growth_facility(gx, y, r[1], r[2], i == 1 and 3 or nil)
    if i > 1 then
      for _, dy in ipairs{-2, 0, 2} do
        ent("pipe", gx - 6, y + dy)
        ent("pipe", gx - 5, y + dy)
      end
    end
    local out = ins("fast-inserter", gx, y + 5, D.south)
    local b = belt(gx, y + 6, 3, D.east)
    fill(b, {r[3]})
    drained(out, b, gx + 3, y + 6, D.east)
    power(math.floor(gx) - 2, math.floor(y) - 6)
  end
end

local function scene_syn()
  local x, y = B.at.syn[1], B.at.syn[2]
  local c, x1, y1, x2, y2 = crusher(x, y, "bte-shattered-synthesis")
  log(string.format("DIRECTOR crusher box %d,%d %d,%d", x1, y1, x2, y2))
  tiles(x1 - 14, y1 - 5, x2 + 14, y2 + 5)
  local row = y1 + 1.5
  source(x1 - 10.5, row, {{"promethium-asteroid-chunk", 50}})
  ins("fast-inserter", x1 - 9.5, row, D.east)
  fill(belt(x1 - 8.5, row, 8, D.east), {"promethium-asteroid-chunk"})
  local feed = ins("fast-inserter", x1 - 0.5, row, D.east)
  log(string.format("DIRECTOR inserter at %.1f,%.1f drops %.1f,%.1f", feed.position.x, feed.position.y,
    feed.drop_position.x, feed.drop_position.y))
  local outs = {
    {{"tungsten-ore"}, {"tungsten-ore"}},
    {{"stone"}, {"stone"}},
    {{"holmium-ore", "bte-flurolite", "uranium-ore"},
      {"holmium-ore", "holmium-ore", "bte-flurolite", "holmium-ore", "uranium-ore", "holmium-ore", "bte-flurolite"}},
  }
  for k, o in ipairs(outs) do
    local ry = y1 + k - 0.5
    local out = ins("fast-inserter", x2 + 0.5, ry, D.east)
    filtered(out, o[1])
    local b = belt(x2 + 1.5, ry, 8, D.east)
    fill(b, o[2])
    drained(out, b, x2 + 9.5, ry, D.east)
  end
  power(x1 - 5, y1 - 2)
  power(x2 + 6, y1 - 2)
end

local function scene_grid()
  local ox, oy = B.at.grid[1], B.at.grid[2]
  tiles(ox - 6, oy - 4, ox + 29, oy + 17)
  local chunks = {
    {"metallic-asteroid-chunk", "metallic", {"iron-ore", "copper-ore", "stone", "stone"}, {"iron-ore", "copper-ore", "stone"}},
    {"carbonic-asteroid-chunk", "carbonic", {"carbon", "stone", "stone"}, {"carbon", "stone"}},
    {"oxide-asteroid-chunk", "oxide", {"ice", "stone", "stone"}, {"ice", "stone"}},
  }
  for r, ch in ipairs(chunks) do
    for col, kind in ipairs{"stone", "flurolite"} do
      local cx, cy = ox + (col - 1) * 15 + 3, oy + (r - 1) * 5 + 1
      local _, x1, y1, x2 = crusher(cx, cy, "bte-" .. ch[2] .. "-asteroid-crushing-" .. kind .. "-focused")
      local row = y1 + 1.5
      source(x1 - 1.5, row, {{ch[1], 50}})
      ins("fast-inserter", x1 - 0.5, row, D.east)
      local out = ins("fast-inserter", x2 + 0.5, row, D.east)
      local seq = {table.unpack(ch[3])}
      if kind == "flurolite" then
        seq = {table.unpack(ch[4])}
        for _, it in ipairs{"bte-flurolite", ch[4][1], "stone", "uranium-ore"} do seq[#seq + 1] = it end
      end
      local b = belt(x2 + 1.5, row, 4, D.east)
      fill(b, seq)
      drained(out, b, x2 + 5.5, row, D.east)
    end
  end
  power(ox - 2, oy + 7)
  power(ox + 13, oy + 7)
  power(ox + 27, oy + 7)
end

local function scene_cond()
  local x, y = B.at.cond[1], B.at.cond[2]
  tiles(x - 15, y - 8, x + 8, y + 8)
  local e = ent("cryogenic-plant", x, y, nil, {recipe = "bte-lithium-focused-condensation"})
  plumb(e, 3, west)
  source(x - 11, y, {{"bte-flurolite", 20}})
  ins("fast-inserter", x - 10, y, D.east)
  fill(belt(x - 9, y, 6, D.east), {"bte-flurolite"})
  ins("fast-inserter", x - 3, y, D.east)
  power(math.floor(x) - 6, math.floor(y) - 4)
  power(math.floor(x) + 5, math.floor(y) + 4)
end

local function scene_cryo2()
  local x, y = B.at.cryo2[1], B.at.cryo2[2]
  tiles(x - 16, y - 8, x + 16, y + 8)
  for i, r in ipairs{{"bte-fluorine-focused-condensation", "bte-flurolite"}, {"bte-ammonia-extraction", "stone"}} do
    local px = x + (i == 1 and -7 or 9)
    local e = ent("cryogenic-plant", px, y, nil, {recipe = r[1]})
    plumb(e, 3, west)
    source(px - 6, y, {{r[2], 50}})
    ins("fast-inserter", px - 5, y, D.east)
    fill(belt(px - 4, y, 1, D.east), {r[2]})
    ins("fast-inserter", px - 3, y, D.east)
  end
  power(math.floor(x), math.floor(y) - 4)
  power(math.floor(x), math.floor(y) + 4)
end

-- Six vanilla crusher recipes in a column on the left and all seven Space Lab ones on the right,
-- red chunks first, rows lined up by chunk. Crushers are turned sideways (3 by 2) with a one-tile
-- gap between rows; a three-tile gap between the columns leaves room for a divider drawn in the
-- edit. A further crusher with no recipe sits out of view; the shot opens its recipe picker.
local SAFE_LEFT = {false, "metallic-asteroid-crushing", "advanced-metallic-asteroid-crushing",
  "carbonic-asteroid-crushing", "advanced-carbonic-asteroid-crushing",
  "oxide-asteroid-crushing", "advanced-oxide-asteroid-crushing"}
local SAFE_RIGHT = {"bte-shattered-synthesis",
  "bte-metallic-asteroid-crushing-stone-focused", "bte-metallic-asteroid-crushing-flurolite-focused",
  "bte-carbonic-asteroid-crushing-stone-focused", "bte-carbonic-asteroid-crushing-flurolite-focused",
  "bte-oxide-asteroid-crushing-stone-focused", "bte-oxide-asteroid-crushing-flurolite-focused"}

-- One 11-tile row from left edge l, top tile row t: chest, inserter, crusher, inserter, belt, drain.
local function safe_unit(l, t, recipe)
  local proto = prototypes.recipe[recipe]
  local input = proto.ingredients[1].name
  local seq = {}
  for _, pr in ipairs(proto.products) do
    if pr.type == "item" and pr.name ~= input then seq[#seq + 1] = pr.name end
  end
  if #seq == 0 then seq = {input} end
  local row = t + 0.5
  ent("crusher", l + 3.5, t + 1, D.east, {recipe = recipe})
  source(l + 0.5, row, {{input, 50}})
  ins("fast-inserter", l + 1.5, row, D.east)
  local out = ins("fast-inserter", l + 5.5, row, D.east)
  local b = belt(l + 6.5, row, 3, D.east)
  fill(b, seq)
  drained(out, b, l + 9.5, row, D.east)
end

local function scene_safe()
  local x, y = B.at.safe[1], B.at.safe[2]
  local top = math.floor(y) - 10
  tiles(x - 13.5, top - 1, x + 13.5, top + 21)
  for r = 1, 7 do
    local t = top + (r - 1) * 3
    if SAFE_LEFT[r] then safe_unit(x - 12.5, t, SAFE_LEFT[r]) end
    safe_unit(x + 1.5, t, SAFE_RIGHT[r])
  end
  tiles(x - 3, y + 40, x + 3, y + 46)
  storage.picker = crusher(x, y + 43)
end

local SCENES = {gf = scene_gf, gf3 = scene_gf3, syn = scene_syn, grid = scene_grid, cond = scene_cond,
  cryo2 = scene_cryo2, safe = scene_safe}

function B.build()
  force = game.forces.player
  storage.drains = {}
  storage.pipes = {}
  storage.demo = {}
  for _, key in ipairs(B.order) do
    local at = B.at[key]
    local platform = force.create_space_platform{name = "Space Lab demo: " .. key, planet = at[3],
      starter_pack = "space-platform-starter-pack"}
    platform.apply_starter_pack(true)
    platform.paused = true
    surf = platform.surface
    -- Aquilo's clouds drift over the deck and make the foundation look see-through.
    surf.show_clouds = false
    storage.demo[key] = surf.name
    -- Tiles set in a chunk that is not generated yet are replaced by empty space when the chunk
    -- generates, which left parts of islands missing; generate the chunks first.
    surf.request_to_generate_chunks({0, 0}, 3)
    surf.request_to_generate_chunks({at[1], at[2]}, 2)
    surf.force_generate_chunk_requests()
    SCENES[key]()
    ent("bte-video-pole", math.floor(at[1]), math.floor(at[2]))
    local e = ent("bte-video-power", math.floor(at[1]) + 0.5, math.floor(at[2]) + 0.5)
    e.electric_buffer_size = 1e12
    e.power_production = 1e10
  end
end

-- Keeps output belts full: an end inserter runs only while its machine's output inserter waits
-- with an item in hand (or while it still holds one itself, so it never freezes mid-swing).
function B.tick()
  for _, d in pairs(storage.drains or {}) do
    if d.src.valid and d.sink.valid then
      local want = d.src.held_stack.valid_for_read or d.sink.held_stack.valid_for_read
      if d.sink.disabled_by_script == want then d.sink.disabled_by_script = not want end
    end
  end
end

-- Infinity pipes set on the tick they are built may stay empty once fluid segments form; set
-- them again a few ticks later.
function B.refill()
  for _, it in pairs(storage.pipes) do
    if it[1].valid then
      it[1].set_infinity_pipe_filter(it[2])
      local f = it[1].get_infinity_pipe_filter()
      if not f then log("DIRECTOR pipe filter lost at " .. it[1].position.x .. "," .. it[1].position.y) end
    end
  end
end

function B.clear_asteroids()
  for _, name in pairs(storage.demo or {}) do
    local sf = game.surfaces[name]
    if sf then
      for _, a in pairs(sf.find_entities_filtered{type = "asteroid"}) do a.destroy() end
    end
  end
end

return B
