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
