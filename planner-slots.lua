-- Free Planner Slots (part of Friday Facts That Never Were)
--
-- Gives one extra inventory slot for each blueprint, blueprint book, deconstruction planner and upgrade
-- planner a player carries, so planners take up no space. Off by default (map setting).
--
-- The slots come from a hidden technology (see data.lua) with one slot per level, so the game takes
-- them back when the mod is removed. A technology belongs to a force, so its players share the slots:
-- they get as many as the player who needs the most.

local SETTING = "friday-facts-free-planner-slots"
local TECHNOLOGY = "friday-facts-planner-slots"
local PLANNER_TYPES = { "blueprint", "blueprint-book", "deconstruction-item", "upgrade-item" }

local planners -- stack size by name of every planner item, other mods' included
local function get_planners()
  if not planners then
    planners = {}
    for _, type in ipairs(PLANNER_TYPES) do
      for name, item in pairs(prototypes.get_item_filtered({ { filter = "type", type = type } })) do
        planners[name] = item.stack_size
      end
    end
  end
  return planners
end

-- Slots the planners take up. The one in the cursor counts too: it needs a slot to be put away in.
local function count_planner_slots(player, main)
  local names, n = get_planners(), 0
  for _, item in pairs(main.get_contents()) do
    if names[item.name] then n = n + math.ceil(item.count / names[item.name]) end
  end
  -- A temporary one, such as from Alt+D, disappears when the player puts it away, so it needs no slot.
  local cursor = player.cursor_stack
  if cursor and cursor.valid_for_read and names[cursor.name] and not player.cursor_stack_temporary then
    n = n + 1
  end
  return n
end

-- The technology starts at level 1, which gives nothing.
local function get_extra(force)
  return force.technologies[TECHNOLOGY].level - 1
end

-- Slots that can go without anything falling out. An empty slot with a filter can't take just any item,
-- so it isn't room. The slot that the stack in the cursor came from isn't either: the game keeps it
-- empty, and drops a stack on the ground instead of using it.
local function count_free_slots(player, main)
  local free, hand = main.count_empty_stacks(false, false), player.hand_location
  if hand and hand.inventory == defines.inventory.character_main then free = free - 1 end
  return math.max(0, free)
end

-- storage.planner_needs, by player index:
--   planners: how many slots the player's planners take up
--   filled: how many extra slots can't go, because the player has too few empty ones
-- Players who are offline or have no character right now keep what they had when last seen, so that
-- nothing falls out of an inventory that can't be checked.
local function measure(player)
  local character = player.character
  local main = character and character.get_main_inventory()
  if not main then return end
  storage.planner_needs = storage.planner_needs or {}
  storage.planner_needs[player.index] = {
    planners = count_planner_slots(player, main),
    filled = math.max(0, get_extra(player.force) - count_free_slots(player, main)),
  }
end

local function get_needed(force)
  local enabled, needed = settings.global[SETTING].value, 0
  for index, need in pairs(storage.planner_needs or {}) do
    local player = game.get_player(index)
    if player and player.force == force then
      needed = math.max(needed, need.filled, enabled and need.planners or 0)
    end
  end
  return needed
end

local function set_extra(force)
  local extra, needed = get_extra(force), get_needed(force)
  if needed < extra then
    -- Another player may have filled a slot without their event having come yet.
    for _, player in pairs(force.connected_players) do measure(player) end
    needed = get_needed(force)
  end
  if needed == extra then return end

  -- To lower a level, the game first takes back all of them, which would drop items on the ground. So
  -- the force gets the same number of slots another way in the meantime.
  local technology = force.technologies[TECHNOLOGY]
  force.character_inventory_slots_bonus = force.character_inventory_slots_bonus + extra
  technology.level = needed + 1
  force.character_inventory_slots_bonus = force.character_inventory_slots_bonus - extra
  technology.enabled = false -- setting the level enables it, which would let players research it
end

local function update(player)
  measure(player)
  set_extra(player.force)
end

for _, name in ipairs({
  "on_player_main_inventory_changed", "on_player_cursor_stack_changed", "on_player_controller_changed",
  "on_player_created", "on_player_joined_game", "on_player_respawned",
}) do
  script.on_event(defines.events[name], function(event) update(game.get_player(event.player_index)) end)
end

-- The slots of the old team are gone before this runs, so items in them are on the ground already.
script.on_event(defines.events.on_player_changed_force, function(event)
  update(game.get_player(event.player_index))
  if event.force.valid then set_extra(event.force) end
end)

-- The items are in the corpse now.
script.on_event(defines.events.on_player_died, function(event)
  if storage.planner_needs then storage.planner_needs[event.player_index] = nil end
  set_extra(game.get_player(event.player_index).force)
end)

script.on_event(defines.events.on_player_removed, function(event)
  if storage.planner_needs then storage.planner_needs[event.player_index] = nil end
  for _, force in pairs(game.forces) do set_extra(force) end
end)

local function update_all()
  for _, player in pairs(game.connected_players) do measure(player) end
  for _, force in pairs(game.forces) do set_extra(force) end
end

-- control.lua calls these, since a mod can only have one handler for each.
return {
  on_init = update_all,
  on_configuration_changed = update_all,
  on_setting_changed = function(event)
    if event.setting == SETTING then update_all() end
  end,
}
