-- Random destinations, for travellers through a gate that has no partner. A destination is a surface
-- the traveller's force has visited, picked at random, and on it the nearest unexplored (uncharted)
-- chunk to the force's spawn position that has collision-free solid ground for the traveller; ties at
-- the same distance go at random. When no uncharted chunk is left in reach (a small bounded surface a
-- radar has fully charted), the traveller lands on the charted chunk farthest from spawn instead. A
-- surface counts as visited when the force has charted the chunk at its spawn position, which landing
-- there does. Islands, cliffs, and enemies are not filtered out, only impassable water, lava, or
-- completely blocked chunks.
--
-- Any surface qualifies, not only planets, so worlds made by other mods without planet prototypes
-- (Space Exploration and similar) work without asking those mods. Only cheap checks reject surfaces:
-- space platforms and the transit limbo by type and name. On a bounded surface the search stays inside
-- the map size. A surface with no ground to stand on (open space) fails the landing check, and the
-- next visited surface is tried.
local Destinations = {}

-- How far out, in chunks, to look for an unexplored one, and how many nearest uncharted chunks on one
-- surface to inspect before giving up when water or lava covers the closest ones.
local SEARCH_CHUNKS = 256
local MAX_CHUNK_TRIES = 32
-- Stays inside the 32x32 uncharted chunk rather than spilling into an adjacent charted chunk.
local CHUNK_SEARCH_RADIUS = 15

local collides_water = {}
local function checks_ground(name)
  local cached = collides_water[name]
  if cached == nil then
    local proto = prototypes.entity[name]
    local layers = proto and proto.collision_mask and proto.collision_mask.layers
    cached = layers ~= nil and layers.water_tile == true
    collides_water[name] = cached
  end
  return cached
end

local LIMBO = "bte-stargate-limbo"

local function is_world(surface)
  return surface and surface.valid and surface.platform == nil and surface.name ~= LIMBO
end

local function chunk_of(position)
  return {x = math.floor(position.x / 32), y = math.floor(position.y / 32)}
end

function Destinations.clear_cache()
  storage.destinations_any = nil
  storage.destinations_exhausted = nil
end

-- The surfaces the force has visited: spawn chunk charted, or a gate of that force already standing
-- on the surface (covers custom scenarios and headless runs, which never chart).
function Destinations.surfaces(force)
  local has_gate = {}
  for _, record in pairs(storage.gates or {}) do
    local entity = record.entity
    if entity and entity.valid and entity.force == force and is_world(entity.surface) then
      has_gate[entity.surface.index] = true
    end
  end
  local surfaces = {}
  for _, surface in pairs(game.surfaces) do
    if is_world(surface) and (has_gate[surface.index]
        or force.is_chunk_charted(surface, chunk_of(force.get_spawn_position(surface)))) then
      surfaces[#surfaces + 1] = surface
    end
  end
  return surfaces
end

-- Asked for every unpaired open gate every few ticks, and each answer walks every surface (about
-- 40 microseconds in a real save), so it is kept for a second. In storage, not a module local, so
-- every multiplayer client gives the same answer.
local ANY_TICKS = 60
function Destinations.any(force)
  local cache = storage.destinations_any
  if not cache or game.tick >= cache.tick + ANY_TICKS or game.tick < cache.tick then
    cache = {tick = game.tick, forces = {}}
    storage.destinations_any = cache
  end
  local any = cache.forces[force.index]
  if any == nil then
    any = #Destinations.surfaces(force) > 0
    cache.forces[force.index] = any
  end
  return any
end

-- Up to `MAX_CHUNK_TRIES` uncharted chunks closest to `center`, sorted nearest first with random
-- tie-breaking. Walks only the four edges of each square ring outwards and stops once no outer ring
-- can beat the `MAX_CHUNK_TRIES`-th candidate's Euclidean distance.
-- `charted(surface, chunk)` defaults to the force's own map; tests pass their own, because headless
-- runs never chart.
local function nearest_uncharted_candidates(force, surface, center, charted)
  charted = charted or function(s, chunk) return force.is_chunk_charted(s, chunk) end
  local candidates = {}
  local probe = {x = center.x, y = center.y}
  local cutoff = math.huge
  local limit = SEARCH_CHUNKS
  -- A bounded surface (width and height 0 mean unlimited) is centred on 0,0. Chunks beyond its edge
  -- are never charted, so they would pass as unexplored; skip them.
  local settings = surface.map_gen_settings
  local half_x = settings.width > 0 and settings.width / 64 or math.huge
  local half_y = settings.height > 0 and settings.height / 64 or math.huge

  local function insert_candidate(x, y, distance)
    local item = {x = x, y = y, d = distance, tie = math.random()}
    local pos = #candidates + 1
    while pos > 1 do
      local prev = candidates[pos - 1]
      if distance < prev.d or (distance == prev.d and item.tie < prev.tie) then
        candidates[pos] = prev
        pos = pos - 1
      else
        break
      end
    end
    candidates[pos] = item
    if #candidates > MAX_CHUNK_TRIES then
      candidates[MAX_CHUNK_TRIES + 1] = nil
    end
    if #candidates == MAX_CHUNK_TRIES then
      cutoff = candidates[MAX_CHUNK_TRIES].d
      limit = math.min(limit, math.floor(math.sqrt(cutoff)))
    end
  end

  local function check(dx, dy)
    local distance = dx * dx + dy * dy
    if distance > cutoff then
      return
    end
    probe.x, probe.y = center.x + dx, center.y + dy
    if probe.x < -half_x or probe.x + 1 > half_x or probe.y < -half_y or probe.y + 1 > half_y then
      return
    end
    if not charted(surface, probe) then
      insert_candidate(probe.x, probe.y, distance)
    end
  end

  check(0, 0)
  local radius = 1
  while radius <= limit do
    for dx = -radius, radius do
      check(dx, -radius)
      check(dx, radius)
    end
    for dy = -radius + 1, radius - 1 do
      check(-radius, dy)
      check(radius, dy)
    end
    radius = radius + 1
  end
  return candidates
end

-- For tests: how many uncharted chunks the search would try on `surface`.
function Destinations.candidate_count(force, surface, charted)
  return #nearest_uncharted_candidates(force, surface, chunk_of(force.get_spawn_position(surface)), charted)
end

-- Finds solid, collision-free ground inside `chunk` for prototype `name`, or nil if water, lava, or
-- obstacles cover the whole chunk. Spidertron bodies have an empty collision mask, so they also check
-- `"character"` to keep their legs off deep ocean or lava.
local function landing_in_chunk(surface, chunk, name)
  local center = {x = chunk.x * 32 + 16, y = chunk.y * 32 + 16}
  if not surface.is_chunk_generated(chunk) then
    surface.request_to_generate_chunks(center, 0)
    surface.force_generate_chunk_requests()
  end
  if checks_ground(name) then
    return surface.find_non_colliding_position(name, center, CHUNK_SEARCH_RADIUS, 1)
  end
  local ground = surface.find_non_colliding_position("character", center, CHUNK_SEARCH_RADIUS, 1)
  if not ground then
    return nil
  end
  return surface.find_non_colliding_position(name, ground, 2, 0.5)
end

-- Up to `MAX_CHUNK_TRIES` charted chunks inside the map, farthest from `center` first: where a
-- traveller lands once no uncharted chunk is left in reach (a small moon or a building interior a radar
-- has fully charted). Walks the surface's generated chunks, so it runs only in that rare case.
local function farthest_charted_candidates(force, surface, center, charted)
  charted = charted or function(s, chunk) return force.is_chunk_charted(s, chunk) end
  local settings = surface.map_gen_settings
  local half_x = settings.width > 0 and settings.width / 64 or math.huge
  local half_y = settings.height > 0 and settings.height / 64 or math.huge
  local candidates = {}
  for chunk in surface.get_chunks() do
    if chunk.x >= -half_x and chunk.x + 1 <= half_x and chunk.y >= -half_y and chunk.y + 1 <= half_y
        and charted(surface, chunk) then
      local dx, dy = chunk.x - center.x, chunk.y - center.y
      candidates[#candidates + 1] = {x = chunk.x, y = chunk.y, d = dx * dx + dy * dy, tie = math.random()}
    end
  end
  table.sort(candidates, function(a, b)
    if a.d ~= b.d then
      return a.d > b.d
    end
    return a.tie < b.tie
  end)
  for k = MAX_CHUNK_TRIES + 1, #candidates do
    candidates[k] = nil
  end
  return candidates
end

local function first_landing(surface, candidates, name)
  for i = 1, #candidates do
    local position = landing_in_chunk(surface, candidates[i], name)
    if position then
      return position
    end
  end
end

-- A surface with no uncharted chunk near spawn, or nowhere at all to land, is remembered briefly so
-- someone standing in an unpaired portal does not rescan or regenerate water chunks every few ticks.
local EXHAUSTED_TICKS = 600
local BLOCKED_TICKS = 60

-- Where on `surface` a traveller of `force` (`name`, `"character"` by default) lands: the nearest
-- uncharted chunk to the force's spawn position with solid collision-free ground; failing that, the
-- charted chunk farthest from it with such ground; or nil when the surface has no ground to land on.
function Destinations.location(force, surface, name, charted)
  name = name or "character"
  storage.destinations_exhausted = storage.destinations_exhausted or {}
  local cache = storage.destinations_exhausted
  local base_key = force.index .. ":" .. surface.index
  local blocked_key = base_key .. ":" .. name
  if cache[blocked_key] and game.tick < cache[blocked_key] then
    return nil
  end
  local center = chunk_of(force.get_spawn_position(surface))
  if not (cache[base_key] and game.tick < cache[base_key]) then
    local candidates = nearest_uncharted_candidates(force, surface, center, charted)
    if #candidates == 0 then
      cache[base_key] = game.tick + EXHAUSTED_TICKS
    else
      cache[base_key] = nil
      local position = first_landing(surface, candidates, name)
      if position then
        cache[blocked_key] = nil
        return position
      end
    end
  end
  local position = first_landing(surface, farthest_charted_candidates(force, surface, center, charted), name)
  if position then
    cache[blocked_key] = nil
    return position
  end
  cache[blocked_key] = game.tick + BLOCKED_TICKS
  return nil
end

-- A random destination for `force` and prototype `name`: a visited surface picked at random and a
-- collision-free position on it. Another surface is tried only when that one has no ground to land on.
function Destinations.pick(force, name)
  local surfaces = Destinations.surfaces(force)
  while #surfaces > 0 do
    local index = math.random(#surfaces)
    local surface = surfaces[index]
    surfaces[index] = surfaces[#surfaces]
    surfaces[#surfaces] = nil
    local position = Destinations.location(force, surface, name)
    if position then
      return surface, position
    end
  end
end

return Destinations
