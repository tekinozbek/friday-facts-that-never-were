-- Craft First (part of Friday Facts That Never Were)
--
-- Adds a recipe to the front of the crafting queue instead of the end: Control + click in the crafting
-- menu, like the game's own clicks without Control.
--
-- The API can't move anything in the queue. So this empties the queue, adds the new items, and then adds
-- everything else again in the same order. That gives all ingredients back for a moment, and the same
-- crafts use them again.

local is_allowed = require("permissions")

local COUNTS = {
  ["friday-facts-craft-first-1"] = 1,
  ["friday-facts-craft-first-5"] = 5,
  ["friday-facts-craft-first-all"] = "all",
}

-- How many inventory slots all ingredients of a queue can take up when they come back.
local function count_slots(queue)
  local slots = 0
  for _, item in ipairs(queue) do
    for _, ingredient in pairs(prototypes.recipe[item.recipe].ingredients) do
      if ingredient.type == "item" then
        slots = slots + math.ceil(ingredient.amount * item.count / prototypes.item[ingredient.name].stack_size)
      end
    end
  end
  return slots
end

-- Whether the player can add a recipe to the queue where they are: some recipes only work on some planets.
local function can_queue(player, recipe)
  if not player.force.recipes[recipe].enabled then return false end
  for _, condition in pairs(prototypes.recipe[recipe].surface_conditions or {}) do
    local value = player.physical_surface.get_property(condition.property)
    if value < condition.min or value > condition.max then return false end
  end
  return true
end

local function craft_first(player, recipe, count)
  if not is_allowed(player, "craft") then return end
  local queue = player.crafting_queue
  local progress = player.crafting_queue_progress
  -- Add the new items at the end first. The game then only uses ingredients that the queue doesn't
  -- need, and tells the player if there aren't enough.
  count = player.begin_crafting({ recipe = recipe, count = count })
  if count == 0 or not queue then return end

  -- A recipe that was disabled after it was queued, or that doesn't work on the planet the player is on
  -- now, can't be added again, so then the new items stay at the end.
  for _, item in ipairs(queue) do
    if not can_queue(player, item.recipe) then return end
  end

  -- Changing the order cancels crafts, and a server can forbid that.
  local group = player.permission_group
  if group and not group.allows_action(defines.input_action.cancel_craft) then return end

  -- Without enough room for the ingredients that come back, the game would drop them on the ground.
  -- The whole team gets the room for a moment, since a player in god mode has no slots bonus of their own.
  local force, spare_slots = player.force, count_slots(player.crafting_queue)
  force.character_inventory_slots_bonus = force.character_inventory_slots_bonus + spare_slots
  for i = player.crafting_queue_size, 1, -1 do
    -- Cancelling a craft also cancels its intermediate products, so the queue can get shorter by more.
    local item = (player.crafting_queue or {})[i]
    if item then player.cancel_crafting({ index = i, count = item.count }) end
  end
  player.begin_crafting({ recipe = recipe, count = count, silent = true })
  for _, item in ipairs(queue) do
    -- The game adds the intermediate products again by itself.
    if not item.prerequisite then
      player.begin_crafting({ recipe = item.recipe, count = item.count, silent = true })
    end
  end
  force.character_inventory_slots_bonus = force.character_inventory_slots_bonus - spare_slots

  -- Adding more of what is being made right now shouldn't start it over.
  local first = player.crafting_queue
  if first and first[1].recipe == queue[1].recipe then player.crafting_queue_progress = progress end
end

for input, count in pairs(COUNTS) do
  script.on_event(input, function(event)
    local player, selected = game.get_player(event.player_index), event.selected_prototype
    if not (selected and selected.base_type == "recipe" and event.in_gui and player.opened_self) then return end
    -- Nobody else can craft, such as a spectator, and the game gives an error if they try.
    if not (player.character or player.controller_type == defines.controllers.god) then return end
    local n = count == "all" and player.get_craftable_count(selected.name) or count
    if n > 0 then craft_first(player, selected.name, n) end
  end)
end

return craft_first
