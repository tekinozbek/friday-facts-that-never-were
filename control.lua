local drills = require("remove-empty-drills")
local keep_ingredients = require("keep-ingredients")
local mu_locomotives = require("mu-locomotives")
local planner_slots = require("planner-slots")
require("craft-first")
require("take-modules")

script.on_init(function()
  drills.on_init()
  planner_slots.on_init()
  keep_ingredients.find_all()
  mu_locomotives.find_all()
end)
script.on_configuration_changed(function(event)
  planner_slots.on_configuration_changed(event)
  keep_ingredients.find_all()
  mu_locomotives.find_all()
end)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  drills.on_setting_changed(event)
  planner_slots.on_setting_changed(event)
  keep_ingredients.on_setting_changed(event)
  mu_locomotives.on_setting_changed(event)
end)

-- Tidy Inserters (part of Friday Facts That Never Were)
--
-- An inserter with nothing to drop into (no belt, chest or machine at its drop position) puts one
-- item on the ground and then waits with the next one in its hand. Mining it gives back the inserter
-- and the held item, but the item on the ground stays. This moves that item into the mining result
-- too, so whoever mined the inserter (player, construction robot or space platform hub) gets it.
-- A space platform can also lose the item in the inserter's hand, so there this saves that one too.
-- On by default (map setting).

-- How far (in tiles) an item's position may be from the drop position and still count as dropped
-- there. Items dropped by hand or spilled nearby land elsewhere and are left alone.
local TOLERANCE = 0.05

-- The item-on-ground lying on the drop position, or nil. LuaSurface.find_entity would also match an
-- item whose box merely covers that point, so this checks the item's own position.
local function find_dropped_item(inserter)
  local pos = inserter.drop_position
  local area = { { pos.x - 0.5, pos.y - 0.5 }, { pos.x + 0.5, pos.y + 0.5 } }
  local best, best_d2 = nil, TOLERANCE * TOLERANCE
  for _, item in pairs(inserter.surface.find_entities_filtered({ name = "item-on-ground", area = area })) do
    local p = item.position
    local dx, dy = p.x - pos.x, p.y - pos.y
    local d2 = dx * dx + dy * dy
    if d2 <= best_d2 then best, best_d2 = item, d2 end
  end
  return best
end

-- The inserter or assembling machine that is being removed right now: its unit number and the tick. The
-- game raises the event for this just before the mined event, but not when it is upgraded or replaced.
local removing = {}

-- A space platform deletes the item in the inserter's hand if it is a material, such as a plate or a
-- science pack, but keeps others, such as ammo. It does this even if its hub is full, and then it
-- doesn't remove the inserter. So this empties the hand first: into the hub, or onto the ground if the
-- hub is full. The platform picks it up from there when there is room.
local function save_held_item(inserter, platform)
  local held = inserter.held_stack
  local hub = platform.hub
  if not (held.valid_for_read and hub and hub.valid) then return end
  local left = held.count - hub.get_inventory(defines.inventory.hub_main).insert(held)
  if left > 0 then
    held.count = left
    inserter.surface.spill_item_stack({
      position = inserter.position, stack = held, force = inserter.force, allow_belts = false,
    })
  end
  held.clear()
end

local function before_removal(event)
  local inserter = event.entity
  removing.unit, removing.tick = inserter.unit_number, event.tick
  if inserter.type ~= "inserter" or not settings.global["friday-facts-tidy-inserters"].value then return end
  -- Players and robots get the held item from the game.
  if event.name == defines.events.on_space_platform_pre_mined then save_held_item(inserter, event.platform) end
end

-- Moves the item lying at the inserter's drop position into the mining result. That
-- buffer grows to fit, so the whole stack always goes in.
local function take_dropped_item(event)
  if not settings.global["friday-facts-tidy-inserters"].value then return end
  local inserter, buffer = event.entity, event.buffer
  if not (inserter and inserter.valid and buffer and buffer.valid) then return end
  -- The game throws away anything that is added to the result of an upgrade, so leave the item there.
  if removing.unit ~= inserter.unit_number or removing.tick ~= event.tick then return end
  if inserter.drop_target then return end -- it drops into something, not onto the ground
  local on_ground = find_dropped_item(inserter)
  if not (on_ground and on_ground.valid) then return end
  local stack = on_ground.stack
  if not stack.valid_for_read then return end

  buffer.insert(stack)
  on_ground.destroy()
end

local function after_removal(event)
  if event.entity.type == "inserter" then
    take_dropped_item(event)
  elseif removing.unit == event.entity.unit_number and removing.tick == event.tick then
    keep_ingredients.on_mined(event)
  end
end

local filters = { { filter = "type", type = "inserter" }, { filter = "type", type = "assembling-machine" } }
for before, after in pairs({
  on_pre_player_mined_item = "on_player_mined_entity",
  on_robot_pre_mined = "on_robot_mined_entity",
  on_space_platform_pre_mined = "on_space_platform_mined_entity",
}) do
  script.on_event(defines.events[before], before_removal, filters)
  script.on_event(defines.events[after], after_removal, filters)
end
