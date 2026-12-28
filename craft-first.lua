-- Craft First (part of Friday Facts That Never Were)
--
-- Adds a recipe to the front of the crafting queue instead of the end: Control + click in the crafting
-- menu, like the game's own clicks without Control.
--
-- The API can't move anything in the queue. So this empties the queue, adds the new items, and then adds
-- everything else again in the same order. That gives all ingredients back for a moment, and the same
-- crafts use them again.

local COUNTS = {
  ["friday-facts-craft-first-1"] = 1,
  ["friday-facts-craft-first-5"] = 5,
  ["friday-facts-craft-first-all"] = "all",
}
-- Room for the ingredients that come back. Without it, a full inventory would drop them on the ground.
local SPARE_SLOTS = 1000

local function craft_first(player, recipe, count)
  local queue = player.crafting_queue
  local progress = player.crafting_queue_progress
  -- Add the new items at the end first. The game then only uses ingredients that the queue doesn't
  -- need, and tells the player if there aren't enough.
  count = player.begin_crafting({ recipe = recipe, count = count })
  if count == 0 or not queue then return end

  -- The whole team gets the room for a moment, since a player in god mode has no slots bonus of their own.
  local force = player.force
  force.character_inventory_slots_bonus = force.character_inventory_slots_bonus + SPARE_SLOTS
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
  force.character_inventory_slots_bonus = force.character_inventory_slots_bonus - SPARE_SLOTS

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
