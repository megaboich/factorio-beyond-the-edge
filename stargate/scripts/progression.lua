local Buildings = require("scripts.buildings")
local Progression = {}
local SPACE_AGE = script.active_mods["space-age"] ~= nil
local ARTIFACTS = "bte-stargate-ancient-artifacts"
local FIRST = "bte-stargate-experimental-gates"
-- What a force mines to find the artifacts. Without a planet, every surface counts.
---@type {item: string, planet: string?}
local DISCOVERY = SPACE_AGE and {item = "scrap", planet = "fulgora"} or {item = "stone"}
local DISCOVERY_COUNT = 10000

-- Research that needs an "allow" map setting. Without it the research counts as missing and
-- stays hidden.
local REQUIRES = {
  duplex = {"allow-two-way"},
  ["double-track"] = {"allow-two-way", "allow-double-track"},
  ["multiple-gates"] = {"allow-multiple-gates"},
  unlimited = {"allow-unlimited"}
}
Progression.REQUIRES = REQUIRES

-- states: optional {setting = bool} to test settings before they are applied.
---@param key string
---@param states GateSettings?
---@return boolean
function Progression.banned(key, states)
  for _, name in ipairs(REQUIRES[key] or {}) do
    local value = states and states[name]
    if value == nil then value = settings.global["bte-stargate-" .. name].value == true end
    if not value then return true end
  end
  return false
end

-- Every upgrade has a cheap twin, bte-stargate-easy-<key>, shown instead while the "easy research"
-- map setting is on. Both versions are kept researched together, so either one grants the upgrade.
local UPGRADES = {"operating-time-1", "operating-time-2", "operating-time-3", "unlimited", "circuit-control",
  "duplex", "rail-transit", "double-track", "multiple-gates"}
Progression.UPGRADES = UPGRADES

---@return boolean
local function easy_mode()
  return settings.global["bte-stargate-easy-research"].value == true
end

---@param force LuaForce
---@param key string
---@return boolean
function Progression.has(force, key)
  local tech = force.technologies["bte-stargate-" .. key]
  local easy = force.technologies["bte-stargate-easy-" .. key]
  return (tech and tech.researched or easy and easy.researched) and not Progression.banned(key) or false
end

-- The other version of a Stargate upgrade, or nil for any other technology.
---@param tech LuaTechnology
---@return LuaTechnology?
local function twin(tech)
  local key = tech.name:match("^bte%-stargate%-easy%-(.+)$")
  if key then return tech.force.technologies["bte-stargate-" .. key] end
  key = tech.name:match("^bte%-stargate%-(.+)$")
  return key and tech.force.technologies["bte-stargate-easy-" .. key] or nil
end

-- Research finished or reversed on one version is mirrored on the other. Writing `researched`
-- raises the same event for the twin, which then finds both versions equal and stops.
---@param event EventData.on_research_finished|EventData.on_research_reversed
function Progression.mirror(event)
  local other = twin(event.research)
  if other and other.researched ~= event.research.researched then other.researched = event.research.researched end
end

-- When the setting changes, carry each upgrade's progress and the research queue over to the
-- version now shown. Progress keeps its fraction: half of the normal cost becomes half of the easy one.
---@param force LuaForce
---@param easy boolean The mode being switched to.
local function switch(force, easy)
  local from_prefix, to_prefix = easy and "bte-stargate-" or "bte-stargate-easy-", easy and "bte-stargate-easy-" or "bte-stargate-"
  local current = force.current_research
  local progress = {}
  for _, key in ipairs(UPGRADES) do
    local from = force.technologies[from_prefix .. key]
    if from and not from.researched then
      progress[key] = current == from and force.research_progress or from.saved_progress
    end
  end
  local queue = {}
  for i, tech in ipairs(force.research_queue) do
    local key = tech.name:sub(#from_prefix + 1)
    queue[i] = tech.name:sub(1, #from_prefix) == from_prefix and progress[key] ~= nil and to_prefix .. key or tech.name
  end
  for key, fraction in pairs(progress) do
    local from, to = force.technologies[from_prefix .. key], force.technologies[to_prefix .. key]
    from.enabled = false
    to.enabled = not Progression.banned(key)
    if fraction > 0 and not to.researched then to.saved_progress = math.min(fraction, 0.999) end
  end
  force.research_queue = queue
end

-- Keep features already in use in 0.1 saves. These are permanent research completions;
-- map settings can hide them and suspend their effects without erasing progress.
---@param force LuaForce
---@param key string
function Progression.grant_legacy(force, key)
  local tech = force.technologies["bte-stargate-" .. key]
  if tech and not tech.researched then tech.researched = true end
end

-- A disabled technology is hidden from the tree (visible_when_disabled is false by default).
-- Shows one version of each upgrade, the easy one while that setting is on, and brings research
-- completed on either version (by an older save, a script, or a merged force) to both.
function Progression.apply_settings()
  local easy = easy_mode()
  local switched = storage.easy_research ~= nil and storage.easy_research ~= easy
  storage.easy_research = easy
  for _, force in pairs(game.forces) do
    if switched then switch(force, easy) end
    for _, key in ipairs(UPGRADES) do
      local tech, cheap = force.technologies["bte-stargate-" .. key], force.technologies["bte-stargate-easy-" .. key]
      if tech and cheap then
        if tech.researched ~= cheap.researched then
          if tech.researched then cheap.researched = true else tech.researched = true end
        end
        local allowed = not Progression.banned(key)
        tech.enabled, cheap.enabled = allowed and not easy, allowed and easy
      end
    end
  end
end

-- Reads the saved lifetime totals, including production before the mod was installed.
---@param force LuaForce
---@return boolean
local function artifacts_found(force)
  if DISCOVERY.planet then
    local planet = game.planets[DISCOVERY.planet]
    local surface = planet and planet.surface
    return surface ~= nil and force.get_item_production_statistics(surface).get_input_count(DISCOVERY.item) >= DISCOVERY_COUNT
  end
  local total = 0
  for _, surface in pairs(game.surfaces) do
    total = total + force.get_item_production_statistics(surface).get_input_count(DISCOVERY.item)
    if total >= DISCOVERY_COUNT then return true end
  end
  return false
end

-- A force that already has the decryption (a 0.1 save) gets the artifacts with it.
function Progression.discover()
  for _, force in pairs(game.forces) do
    local tech = force.technologies[ARTIFACTS]
    if tech and not tech.researched and tech.enabled and (force.technologies[FIRST].researched or artifacts_found(force)) then
      force.script_trigger_research(ARTIFACTS)
    end
  end
end

-- Capture one duration for both ends when the connection opens. Nil means unlimited.
---@param force LuaForce
---@return integer?
function Progression.limit(force)
  if Progression.has(force, "unlimited") then return nil end
  if Progression.has(force, "operating-time-3") then return 136800 end
  if Progression.has(force, "operating-time-2") then return 72000 end
  if Progression.has(force, "operating-time-1") then return 36000 end
  return 18000
end

local BUILDINGS = {"bte-stargate-construction-site", "bte-stargate-assembling", table.unpack(Buildings.names)}

-- Only checked at placement, never during adoption. Count the new entity separately from
-- existing reservations, including sites belonging to other forces or placed this tick.
---@param entity LuaEntity
---@return boolean
function Progression.may_build(entity)
  if Progression.has(entity.force, "multiple-gates") then return true end
  for _, other in pairs(entity.surface.find_entities_filtered({name = BUILDINGS, limit = 2})) do
    if other ~= entity then return false end
  end
  return true
end

return Progression
