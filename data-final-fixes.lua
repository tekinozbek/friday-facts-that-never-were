-- Dead Tree Filter (part of Friday Facts That Never Were)
--
-- The deconstruction planner's filter menu has one "Tree" entry for all of Nauvis's trees, dead ones
-- included, because each points to tree-01 as its deconstruction_alternative. This points the dead
-- trees to one of their own instead, which gives them a separate entry under Environment. The game
-- does the filtering. "Trees/rocks only" still takes every tree.
-- Off by default (startup setting), because it changes what "Tree" filters in existing planners mark.

local ENTRY = "dead-tree-desert" -- the entry's icon and name come from this one

-- The base game's leafless trees. dry-tree and dry-hairy-tree count: the game gives them the same
-- near-zero pollution absorption as the ones named "dead".
local BASE_DEAD_TREES = {
  ["dead-dry-hairy-tree"] = true,
  ["dead-grey-trunk"] = true,
  ["dead-tree-desert"] = true,
  ["dry-hairy-tree"] = true,
  ["dry-tree"] = true,
}

local trees = data.raw.tree
if settings.startup["friday-facts-dead-tree-filter"].value and trees[ENTRY] then
  for name, tree in pairs(trees) do
    -- Other mods' trees count when "dead" is a word in their name, as in dead-oak or oak_dead_2.
    if BASE_DEAD_TREES[name] or name:lower():find("%f[%a]dead%f[%A]") then
      tree.deconstruction_alternative = ENTRY
    end
  end
  trees[ENTRY].deconstruction_alternative = nil
  trees[ENTRY].localised_name = { "friday-facts.dead-tree" }
end

-- Remove Empty Drills: how far a drill's mining area can be from the drill, which can't be read at runtime.
local max_offset = 0
for _, drill in pairs(data.raw["mining-drill"]) do
  local offset = drill.resource_searching_offset
  if offset then
    max_offset = math.max(max_offset, math.abs(offset.x or offset[1]), math.abs(offset.y or offset[2]))
  end
end
data:extend({ { type = "mod-data", name = "friday-facts-drills", data = { max_offset = max_offset } } })

-- Craft Anywhere: lifts the surface conditions on recipes (such as biochambers only on Gleba).
-- Entities keep theirs, so where something can be built doesn't change.
-- Off by default (startup setting).
if settings.startup["friday-facts-craft-anywhere"].value then
  for _, recipe in pairs(data.raw.recipe) do
    recipe.surface_conditions = nil
  end
end

-- Keep Ingredients: this lets keep-ingredients.lua look up a machine by its unit number.
for _, machine in pairs(data.raw["assembling-machine"]) do
  machine.flags = machine.flags or {}
  table.insert(machine.flags, "get-by-unit-number")
end

-- MU Locomotives: hidden copies of each locomotive fuel with more acceleration and other top speeds.
-- mu-locomotives.lua says what they are for. Each kind of copy has:
--   step: how much power it adds, so 1 doubles it
--   ratio: multiplies the top speed of the fuel, for trains with one kind of fuel
--   top: or a fixed top speed, for mixed fuels
local MU = "friday-facts-mu-"
-- The game can't have more than 65535 items. With very many fuels, each one gets fewer kinds of copies.
local MAX_COPIES, MAX_ITEMS = 10000, 60000

-- A higher ratio only comes with more power, since it is for more locomotives on the other side.
local function get_kinds(steps, ratios, mixed)
  local kinds = {}
  for _, step in ipairs(steps) do
    for _, ratio in ipairs(ratios) do
      if ratio == 1 or step >= 0.35 * ratio then table.insert(kinds, { step = step, ratio = ratio }) end
    end
    if mixed then
      table.insert(kinds, { step = step, top = 0.75 })
      for top = 1, 1.151, 0.025 do
        if step <= 4 then table.insert(kinds, { step = step, top = top }) end
        if step >= 3 / 4 and step <= 6 then table.insert(kinds, { step = step, top = 2 * top }) end
      end
    end
  end
  return kinds
end

local ALL_STEPS = { 1 / 4, 1 / 3, 1 / 2, 2 / 3, 3 / 4, 1, 5 / 4, 3 / 2, 2, 5 / 2, 3, 4, 5, 6, 7, 8 }
local ALL_RATIOS = { 1, 3 / 2, 2, 3, 4, 5, 6, 7, 8 }
local kind_lists = {
  get_kinds(ALL_STEPS, ALL_RATIOS, true),
  get_kinds(ALL_STEPS, ALL_RATIOS, false),
  get_kinds({ 1 / 3, 1 / 2, 1, 2, 4 }, { 1, 2, 4 }, false),
  get_kinds({ 1 / 2, 1, 2 }, { 1, 2 }, false),
}

local locomotive_fuels = {}
for _, locomotive in pairs(data.raw.locomotive) do
  if locomotive.energy_source.type == "burner" then
    for _, category in pairs(locomotive.energy_source.fuel_categories or { "chemical" }) do
      locomotive_fuels[category] = true
    end
  end
end

local fuels, item_count = {}, 0
for type_name in pairs(defines.prototypes.item) do
  for _, item in pairs(data.raw[type_name] or {}) do
    item_count = item_count + 1
    for _, category in pairs(item.fuel_value and item.fuel_categories or {}) do
      if locomotive_fuels[category] then
        table.insert(fuels, item)
        break
      end
    end
  end
end

-- The first list that fits. If none does, there are no copies, and the feature does nothing.
local kinds = {}
for _, list in ipairs(kind_lists) do
  if #list * #fuels <= math.min(MAX_COPIES, MAX_ITEMS - item_count) then
    kinds = list
    break
  end
end

local copies = {
  { type = "mod-data", name = MU .. "kinds", data = { kinds = kinds } },
  -- Nothing burns this category, so the copies are never shown as a fuel.
  { type = "fuel-category", name = MU .. "fuel", hidden = true, hidden_in_factoriopedia = true },
}
for _, item in ipairs(fuels) do
  local name = item.name
  local multiplier = item.fuel_acceleration_multiplier or 1
  local bonus = item.fuel_acceleration_multiplier_quality_bonus or 0.3 * math.max(0, multiplier - 1)
  local top = item.fuel_top_speed_multiplier or 1
  local top_bonus = item.fuel_top_speed_multiplier_quality_bonus or 0.3 * math.max(0, top - 1)
  for i, kind in ipairs(kinds) do
    table.insert(copies, {
      type = "item",
      name = MU .. i .. "-" .. name,
      localised_name = item.localised_name
        or { "?", { "item-name." .. name }, { "entity-name." .. (item.place_result or name) }, name },
      icon = item.icon,
      icon_size = item.icon_size,
      icons = item.icons,
      stack_size = 1,
      hidden = true,
      hidden_in_factoriopedia = true,
      auto_recycle = false,
      fuel_categories = { MU .. "fuel" },
      fuel_value = item.fuel_value,
      fuel_acceleration_multiplier = multiplier * (1 + kind.step),
      fuel_acceleration_multiplier_quality_bonus = bonus * (1 + kind.step),
      fuel_top_speed_multiplier = kind.top or top * kind.ratio,
      fuel_top_speed_multiplier_quality_bonus = kind.top and 0 or top_bonus * kind.ratio,
      fuel_emissions_multiplier = item.fuel_emissions_multiplier,
      fuel_glow_color = item.fuel_glow_color,
      burnt_result = item.burnt_result,
    })
  end
end
data:extend(copies)
