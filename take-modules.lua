-- Take Modules (part of Friday Facts That Never Were)
--
-- Moves all modules from the building under the mouse to the player's inventory, without opening the
-- building. The key is Alt + middle click.

local is_allowed = require("permissions")

local function message(player, text)
  player.create_local_flying_text({ text = text, create_at_cursor = true })
end

local function fail(player, text)
  message(player, text)
  player.play_sound({ path = "utility/cannot_build" })
end

local function take_modules(player, building)
  local modules = building.get_module_inventory()
  if not modules or modules.is_empty() then return end
  -- The same limits as opening the building and taking the modules out by hand.
  local mine = building.force == player.force or building.force.get_friend(player.force)
  if not (mine and building.operable) then return fail(player, { "not-operable" }) end
  if not player.can_reach_entity(building) then return fail(player, { "cant-reach" }) end
  if not is_allowed(player, "open_gui", "stack_transfer") then return end

  local inventory = player.get_main_inventory()
  local taken = {}
  for i = 1, #modules do
    local stack = modules[i]
    if stack.valid_for_read then
      local icon = "[item=" .. stack.name .. ",quality=" .. stack.quality.name .. "]"
      local count = inventory.insert(stack)
      if count > 0 then
        if not taken[icon] then
          taken[icon] = 0
          taken[#taken + 1] = icon
        end
        taken[icon] = taken[icon] + count
        stack.count = stack.count - count
      end
    end
  end

  -- What doesn't fit stays in the building.
  if not modules.is_empty() then fail(player, { "inventory-full-message.main" }) end
  if #taken == 0 then return end
  for i, icon in ipairs(taken) do taken[i] = "+" .. taken[icon] .. " " .. icon end
  player.create_local_flying_text({ text = table.concat(taken, "  "), position = building.position })
  player.play_sound({ path = "utility/inventory_move" })
end

script.on_event("friday-facts-take-modules", function(event)
  local player = game.get_player(event.player_index)
  -- Only a player who is really there can take items, so not in remote view or as a spectator.
  local controller = player.controller_type
  if controller ~= defines.controllers.character and controller ~= defines.controllers.god
    and controller ~= defines.controllers.editor then return end
  if player.selected then take_modules(player, player.selected) end
end)
