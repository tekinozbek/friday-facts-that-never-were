-- Checks mining an inserter by hand (Tidy Inserters), Craft First, Take Modules, Free Planner Slots and
-- the fuel bars of MU Locomotives. A new headless map has no player, so this runs on tests/player.zip, an empty map that has one. Each step starts
-- STEP_TICKS after the last, since the game raises inventory events at the end of a tick. Results go to
-- script-output/friday-facts-player-test.txt and the log; the last line is "RESULT PASS" or
-- "RESULT FAIL".

local OUT = "friday-facts-player-test.txt"
local SETTING = "friday-facts-free-planner-slots"
local STEP_TICKS = 3
local PLANNERS = { "blueprint", "blueprint-book", "deconstruction-planner", "upgrade-planner" }

local lines, ok = {}, true
local function say(s)
  lines[#lines + 1] = s
  log(s)
  helpers.write_file(OUT, table.concat(lines, "\n") .. "\n")
end

local p, s -- the player and the surface they are on
local base -- the character's slots without any planner
local corpse, before
local flood -- whether stone comes in every tick, as if robots brought it

local function main() return p.character.get_main_inventory() end
local function technology() return p.force.technologies["friday-facts-planner-slots"] end
-- The extra slots this feature gives, without those from other mods and research.
local function extra() return technology().level - 1 end
local function stone() return main().get_item_count("stone") end
local function set(value) remote.call("friday-facts-test-hook", "set", SETTING, value) end
local function on_ground()
  local n = 0
  for _, e in pairs(s.find_entities_filtered({ name = "item-on-ground" })) do n = n + e.stack.count end
  return n
end
-- Fills every empty slot with a stack of stone.
local function fill()
  main().insert({ name = "stone", count = 50 * main().count_empty_stacks() })
end
local function eq(got, want, what)
  local good = got == want
  say((good and "PASS " or "FAIL ") .. what .. " (" .. tostring(got) .. (good and "" or ", want " .. tostring(want)) .. ")")
  if not good then ok = false end
end
local function new_character()
  return s.create_entity({ name = "character", position = { 0, 0 }, force = p.force })
end

-- Mines an inserter that holds an iron plate and has dropped a copper plate. The slots left are filled
-- with stone except for free of them (all are left empty if nil).
local function mine_inserter(free)
  main().clear()
  if free then main().insert({ name = "stone", count = 50 * (#main() - free) }) end
  -- Room for a rocket silo, so nothing is at the drop position.
  local position = s.find_non_colliding_position("rocket-silo", { 0, 0 }, 200, 1)
  local inserter = s.create_entity({ name = "inserter", position = position, force = p.force })
  local drop = inserter.drop_position
  s.create_entity({ name = "item-on-ground", position = drop, stack = { name = "copper-plate" } })
  inserter.held_stack.set_stack({ name = "iron-plate" })
  local mined = p.mine_entity(inserter)
  local result = { mined = mined, dropped = 0, items = {} }
  for _, name in ipairs({ "inserter", "iron-plate", "copper-plate" }) do
    result.items[#result.items + 1] = main().get_item_count(name)
  end
  result.items = table.concat(result.items, ",")
  for _, e in pairs(s.find_entities_filtered({ name = "item-on-ground", position = drop, radius = 10 })) do
    result.dropped = result.dropped + e.stack.count
    e.destroy()
  end
  if inserter.valid then inserter.destroy() end
  main().clear()
  return result
end

local function hand_mining()
  local r = mine_inserter()
  eq(r.mined, true, "an inserter can be mined by hand")
  eq(r.items, "1,1,1", "the player gets the inserter, the held plate and the dropped plate")
  eq(r.dropped, 0, "and nothing is left on the ground")
  r = mine_inserter(1)
  eq(r.items, "1,0,0", "with one free slot, the player gets the inserter")
  eq(r.dropped, 2, "and both plates are on the ground")
  r = mine_inserter(0)
  eq(r.mined, false, "with a full inventory, the inserter isn't mined")
  eq(r.dropped, 1, "and the dropped plate stays on the ground")
end

-- Builds a fast inserter over an inserter that holds an iron plate and has dropped a copper plate.
local function replacing()
  main().clear()
  local position = s.find_non_colliding_position("rocket-silo", p.position, 200, 1)
  p.teleport({ position.x + 3, position.y })
  local old = s.create_entity({ name = "inserter", position = position, force = p.force })
  local drop = old.drop_position
  s.create_entity({ name = "item-on-ground", position = drop, stack = { name = "copper-plate" } })
  old.held_stack.set_stack({ name = "iron-plate" })
  p.cursor_stack.set_stack({ name = "fast-inserter" })
  position = old.position
  p.build_from_cursor({ position = position, direction = old.direction })
  local new = s.find_entities_filtered({ name = "fast-inserter", position = position, radius = 0.5 })[1]
  eq(new ~= nil and not old.valid, true, "a fast inserter can be built over an inserter")
  local iron = main().get_item_count("iron-plate") + (new and new.held_stack.valid_for_read and new.held_stack.count or 0)
  local copper = main().get_item_count("copper-plate")
  for _, e in pairs(s.find_entities_filtered({ name = "item-on-ground", position = drop, radius = 5 })) do
    if e.stack.name == "copper-plate" then copper = copper + e.stack.count else iron = iron + e.stack.count end
    e.destroy()
  end
  eq(iron .. "," .. copper, "1,1", "and neither the held plate nor the dropped plate is lost")
  if new then new.destroy() end
  p.cursor_stack.clear()
  main().clear()
end

local function craft(recipe, count) return p.begin_crafting({ recipe = recipe, count = count }) end
local function craft_first(recipe, count)
  remote.call("friday-facts-test-hook", "craft_first", p, recipe, count)
end
-- Runs a function while the player's permission group doesn't allow an action.
local function without_permission(action, run)
  local old, group = p.permission_group, game.permissions.create_group("friday-facts-test")
  group.set_allows_action(defines.input_action[action], false)
  group.add_player(p)
  run()
  if old then old.add_player(p) end
  group.destroy()
end
-- What the player asked for, in order, such as "2 pipe, 1 iron-chest".
local function queue()
  local crafts = {}
  for _, item in ipairs(p.crafting_queue or {}) do
    if not item.prerequisite then crafts[#crafts + 1] = item.count .. " " .. item.recipe end
  end
  return table.concat(crafts, ", ")
end
local function clear_queue()
  while p.crafting_queue do
    local last = p.crafting_queue[p.crafting_queue_size]
    p.cancel_crafting({ index = last.index, count = last.count })
  end
  main().clear()
end

local function crafting()
  for _, recipe in ipairs({ "electronic-circuit", "inserter" }) do p.force.recipes[recipe].enabled = true end
  main().insert({ name = "iron-plate", count = 100 })
  main().insert({ name = "copper-plate", count = 100 })
  craft_first("iron-chest", 1)
  eq(queue(), "1 iron-chest", "Craft First with an empty queue: crafts it")
  craft("inserter", 3)
  craft_first("electronic-circuit", 4)
  eq(queue(), "4 electronic-circuit, 1 iron-chest, 3 inserter", "a circuit goes before the rest of the queue")
  eq(p.crafting_queue[1].recipe, "copper-cable", "and its cables go before it")
  craft_first("inserter", 1)
  eq(queue(), "1 inserter, 4 electronic-circuit, 1 iron-chest, 3 inserter", "the newest one is first")
  -- 4 inserters and 4 circuits need 24 cables (12 copper). 8 circuits and 4 gears, with the chest and
  -- the inserters' own plates, need 28 iron.
  eq(main().get_item_count("copper-plate"), 88, "no copper is wasted")
  eq(main().get_item_count("iron-plate"), 72, "and no iron")
  clear_queue()

  main().insert({ name = "iron-plate", count = 30 })
  craft("iron-chest", 3)
  craft_first("iron-gear-wheel", 5)
  eq(queue(), "3 iron-gear-wheel, 3 iron-chest", "iron for only 3 of 5 gears: crafts 3, and the chests stay")
  craft_first("pipe", 1)
  eq(queue(), "3 iron-gear-wheel, 3 iron-chest", "no iron left: the queue stays the same")
  clear_queue()

  main().insert({ name = "iron-plate", count = 300 })
  craft("iron-chest", 30)
  fill()
  local ground, slots = on_ground(), #main()
  craft_first("iron-gear-wheel", 1)
  eq(queue(), "1 iron-gear-wheel, 30 iron-chest", "with a full inventory: the queue is right")
  eq(on_ground(), ground, "and nothing is on the ground")
  eq(#main(), slots, "and the inventory has as many slots as before")
  clear_queue()
  for _, e in pairs(s.find_entities_filtered({ name = "item-on-ground" })) do e.destroy() end

  -- More ingredients than 1000 slots can hold.
  local chests, bonus = 0, p.force.character_inventory_slots_bonus
  for _ = 1, 14 do
    main().insert({ name = "iron-plate", count = 8000 })
    chests = chests + craft("iron-chest", 1000)
  end
  eq(chests, 14000, "a very long queue")
  main().clear()
  main().insert({ name = "iron-plate", count = 2 })
  fill()
  craft_first("iron-gear-wheel", 1)
  eq(queue(), "1 iron-gear-wheel, 14000 iron-chest", "a gear goes before it, and no chest is lost")
  eq(on_ground(), 0, "and nothing is on the ground")
  eq(p.force.character_inventory_slots_bonus, bonus, "and the team's bonus is as before")
  main().clear()
  while p.crafting_queue do -- in parts, so that nothing falls on the ground
    p.cancel_crafting({ index = p.crafting_queue_size, count = 500 })
    main().clear()
  end

  -- A scenario or another mod can disable a recipe that is in the queue.
  for disabled, name in pairs({ ["iron-chest"] = "iron-chest", ["electronic-circuit"] = "inserter" }) do
    main().insert({ name = "iron-plate", count = 50 })
    main().insert({ name = "copper-plate", count = 50 })
    craft(name, 2)
    p.force.recipes[disabled].enabled = false
    craft_first("iron-gear-wheel", 1)
    eq(queue(), "2 " .. name .. ", 1 iron-gear-wheel", disabled .. " was disabled: nothing is lost, and the gear goes to the end")
    p.force.recipes[disabled].enabled = true
    clear_queue()
  end

  main().insert({ name = "iron-plate", count = 50 })
  craft("iron-chest", 1)
  without_permission("craft", function() craft_first("iron-gear-wheel", 1) end)
  eq(queue(), "1 iron-chest", "without permission to craft: the queue stays the same")
  craft_first("iron-gear-wheel", 1)
  eq(queue(), "1 iron-gear-wheel, 1 iron-chest", "with permission again: the gear goes first")
  clear_queue()
  main().insert({ name = "iron-plate", count = 50 })
  craft("iron-chest", 1)
  without_permission("cancel_craft", function() craft_first("iron-gear-wheel", 1) end)
  eq(queue(), "1 iron-chest, 1 iron-gear-wheel", "without permission to cancel crafts: the gear goes to the end")
  clear_queue()

  -- The player can go to another planet while a recipe is in the queue.
  local pressure = s.get_property("pressure")
  main().insert({ name = "iron-plate", count = 50 })
  s.set_property("pressure", 1000)
  craft("friday-facts-planet-recipe", 2)
  craft_first("iron-gear-wheel", 1)
  eq(queue(), "1 iron-gear-wheel, 2 friday-facts-planet-recipe", "a recipe that works on this planet: the gear goes first")
  for _, other in ipairs({ 800, 1200 }) do
    clear_queue()
    main().insert({ name = "iron-plate", count = 50 })
    s.set_property("pressure", 1000)
    craft("friday-facts-planet-recipe", 2)
    s.set_property("pressure", other)
    craft_first("iron-gear-wheel", 1)
    eq(queue(), "2 friday-facts-planet-recipe, 1 iron-gear-wheel", "on a planet where it doesn't work: nothing is lost, and the gear goes to the end")
  end
  s.set_property("pressure", pressure)
  clear_queue()

  -- God mode has its own inventory, and no character.
  local character = p.character
  p.set_controller({ type = defines.controllers.god })
  local god = p.get_main_inventory()
  god.clear()
  god.insert({ name = "iron-plate", count = 400 })
  craft("iron-chest", 30)
  god.insert({ name = "stone", count = 50 * god.count_empty_stacks() })
  slots = #god
  craft_first("iron-gear-wheel", 1)
  eq(queue(), "1 iron-gear-wheel, 30 iron-chest", "in god mode with a full inventory: the queue is right")
  eq(on_ground(), 0, "and nothing is on the ground")
  eq(#god, slots, "and the inventory has as many slots as before")
  god.clear()
  while p.crafting_queue do p.cancel_crafting({ index = p.crafting_queue_size, count = 1000 }) end
  god.clear()
  p.set_controller({ type = defines.controllers.character, character = character })

  main().insert({ name = "iron-plate", count = 100 })
  craft("iron-chest", 2)
  p.crafting_queue_progress = 0.5
  craft_first("iron-chest", 1)
  eq(queue(), "3 iron-chest", "more of what is being made: joins it")
  eq(p.crafting_queue_progress, 0.5, "and the progress stays")
  clear_queue()
end

local function modules()
  local function build(name, items, distance, force)
    local position = s.find_non_colliding_position("rocket-silo", { p.position.x + distance, p.position.y }, 200, 1)
    local building = s.create_entity({ name = name, position = position, force = force or p.force })
    for i, item in ipairs(items) do building.get_module_inventory()[i].set_stack(item) end
    p.teleport({ position.x + distance, position.y + 3 })
    return building
  end
  -- Points at the building and presses the key.
  local function take(building)
    p.selected = building
    eq(p.selected, building, "the mouse is on " .. building.name)
    remote.call("friday-facts-test-hook", "take_modules", p)
  end
  local function count(inventory, name, quality)
    return inventory.get_item_count({ name = name, quality = quality or "normal" })
  end
  local function left(building) return building.get_module_inventory().get_item_count() end
  local speed, rare = "speed-module", { name = "speed-module", quality = "rare" }

  for name, slots in pairs({ ["assembling-machine-3"] = 4, ["electric-mining-drill"] = 3, lab = 2, beacon = 2,
    ["electric-furnace"] = 2 }) do
    local items = {}
    for i = 1, slots do items[i] = speed end
    local building = build(name, items, 0)
    eq(left(building), slots, name .. " has " .. slots .. " modules")
    take(building)
    eq(count(main(), speed) .. "," .. left(building), slots .. ",0", "Take Modules: the player gets them all")
    building.destroy()
    main().clear()
  end

  local machine = build("assembling-machine-3", { speed, rare, "productivity-module", rare }, 0)
  take(machine)
  eq(count(main(), speed) .. "," .. count(main(), speed, "rare") .. "," .. count(main(), "productivity-module"),
    "1,2,1", "different modules keep their quality")
  take(machine)
  eq(main().get_item_count(), 4, "with no modules left: nothing happens")
  main().clear()
  machine.destroy()

  machine = build("assembling-machine-3", { speed, speed, "productivity-module", speed }, 0)
  main().insert({ name = "stone", count = 50 * (#main() - 1) })
  take(machine)
  eq(count(main(), speed) .. "," .. left(machine), "3,1", "with one free slot: 3 fit, and the other kind stays")
  main().clear()
  main().insert({ name = "stone", count = 50 * #main() })
  take(machine)
  eq(left(machine), 1, "with a full inventory: it stays in the machine")
  eq(on_ground(), 0, "and nothing is on the ground")
  main().clear()
  machine.destroy()

  machine = build("assembling-machine-3", { speed }, 50)
  take(machine)
  eq(left(machine), 1, "too far away: nothing happens")
  machine.destroy()
  machine = build("assembling-machine-3", { speed }, 0, "enemy")
  take(machine)
  eq(left(machine), 1, "a building of the enemy: nothing happens")
  machine.destroy()
  machine = build("assembling-machine-3", { speed }, 0)
  machine.operable = false
  take(machine)
  eq(left(machine), 1, "a building that can't be opened: nothing happens")
  machine.destroy()

  machine = build("assembling-machine-3", { speed }, 0)
  for _, action in ipairs({ "open_gui", "stack_transfer" }) do
    without_permission(action, function() take(machine) end)
    eq(left(machine), 1, "without permission for " .. action .. ": nothing happens")
  end
  take(machine)
  eq(left(machine), 0, "with permission again: it works")
  main().clear()
  machine.destroy()

  machine = build("assembling-machine-3", { speed }, 0)
  p.set_controller({ type = defines.controllers.remote, position = machine.position, surface = s })
  take(machine)
  eq(left(machine), 1, "in remote view: nothing happens")
  p.set_controller({ type = defines.controllers.character, character = p.character })
  take(machine)
  eq(left(machine), 0, "back from remote view: it works again")
  main().clear()
  machine.destroy()

  local chest = s.create_entity({ name = "iron-chest", position = p.position, force = p.force })
  take(chest)
  chest.destroy()
  local ghost = s.create_entity({ name = "entity-ghost", inner_name = "assembling-machine-3", force = p.force,
    position = s.find_non_colliding_position("rocket-silo", p.position, 200, 1) })
  take(ghost)
  ghost.destroy()
  take(p.character)
  eq(main().is_empty(), true, "things without modules: nothing happens")
end

-- Dry ground to build on.
local function make_ground()
  s.request_to_generate_chunks({ 0, 0 }, 2)
  s.force_generate_chunk_requests()
  local tiles = {}
  for x = -40, 39 do
    for y = -40, 39 do tiles[#tiles + 1] = { name = "grass-1", position = { x, y } } end
  end
  s.set_tiles(tiles)
end

local steps = {
  function()
    make_ground()
    p.set_controller({ type = defines.controllers.character, character = new_character() })
    main().clear()
    base = #main()
    hand_mining()
    replacing()
    crafting()
    modules()
    eq(settings.global[SETTING].value, false, "Free Planner Slots is off by default")
    main().insert("blueprint")
  end,
  function()
    eq(#main(), base, "off: a planner adds no slot")
    main().clear()
    p.character.character_inventory_slots_bonus = 1 -- as another mod would
  end,
  function()
    -- A stack from the last slot in the cursor, and the other mod takes that slot back.
    main().insert({ name = "stone", count = 50 * base })
    p.cursor_stack.set_stack({ name = "stone", count = 50 })
    p.hand_location = { inventory = defines.inventory.character_main, slot = base + 1 }
  end,
  function()
    p.character.character_inventory_slots_bonus = 0
  end,
  function()
    main().remove({ name = "stone", count = 1 })
  end,
  function()
    eq(extra(), 0, "off: another mod takes away the slot of the stack in the cursor, and this adds none")
    eq(#main(), base, "and the inventory has its normal size")
    p.cursor_stack.clear()
    main().clear()
    set(true)
  end,
  function()
    eq(#main(), base, "no planners: no extra slots")
    for _, name in ipairs(PLANNERS) do main().insert(name) end
    main().insert({ name = "blueprint", quality = "rare" })
  end,
  function()
    eq(#main(), base + 5, "one of each planner and a rare blueprint: 5 extra slots")
    fill()
    eq(stone(), 50 * base, "all the normal slots still hold items")
    before = on_ground()
    main().remove("blueprint")
  end,
  function()
    eq(#main(), base + 4, "a planner removed from a full inventory: its slot goes")
    eq(stone(), 50 * base, "and no stone is lost")
    -- Full, with nothing but stone and planners. Now a planner that disappears when put away.
    p.cursor_stack.set_stack("deconstruction-planner")
    p.cursor_stack_temporary = true
    eq(p.cursor_stack_temporary, true, "holding a temporary planner")
  end,
  function()
    eq(#main(), base + 4, "a temporary planner in the cursor: no slot")
    p.clear_cursor()
    eq(p.cursor_stack.valid_for_read, false, "and it's gone when put away")
    -- Now one more planner to keep, by way of the cursor.
    p.cursor_stack.set_stack("deconstruction-planner")
  end,
  function()
    eq(#main(), base + 5, "a planner in the cursor of a player with a full inventory: a slot to put it in")
    eq(p.clear_cursor(), true, "clearing the cursor puts it away")
  end,
  function()
    eq(#main(), base + 5, "put away: still one slot for it")
    eq(main().get_item_count("deconstruction-planner"), 2, "and it's in the inventory")
    -- Swap planners for stone within one tick, so there is no room to take their slots back.
    main().remove({ name = "deconstruction-planner", count = 2 })
    fill()
  end,
  function()
    eq(#main(), base + 5, "planners replaced by stone: the slots stay while they hold items")
    eq(stone(), 50 * (base + 2), "and no stone is lost")
    main().remove({ name = "stone", count = 50 })
  end,
  function()
    eq(#main(), base + 4, "one slot emptied: one extra slot goes")
    main().remove({ name = "stone", count = 50 })
  end,
  function()
    eq(#main(), base + 3, "another emptied: only the slots for the 3 planners left")
    eq(on_ground(), before, "nothing dropped on the ground so far")
    set(false)
  end,
  function()
    eq(#main(), base + 3, "turned off with a full inventory: the slots stay for now")
    -- What a click on a stack does: it goes to the cursor, and the game keeps its slot empty.
    local _, slot = main().find_item_stack("stone")
    p.cursor_stack.transfer_stack(main()[slot])
    p.hand_location = { inventory = defines.inventory.character_main, slot = slot }
  end,
  function()
    eq(#main(), base + 3, "a stack picked up from a full inventory: the slots stay")
    eq(on_ground(), before, "and nothing dropped on the ground")
    eq(p.clear_cursor(), true, "and the stack can be put back")
  end,
  function()
    eq(#main(), base + 3, "put back: the slots are still there")
    main().remove({ name = "stone", count = 100 })
  end,
  function()
    eq(#main(), base + 1, "turned off, two slots emptied: two extra slots go")
    main().remove({ name = "stone", count = 500 })
  end,
  function()
    eq(#main(), base, "turned off with room: no extra slots")
    eq(extra(), 0, "and the technology is back to where it started")
    eq(technology().enabled, false, "and can't be researched")
    eq(technology().prototype.hidden, true, "and is hidden")
    eq(main().get_item_count("blueprint-book") + main().get_item_count("upgrade-planner"), 2, "and the planners are kept")
    set(true)
  end,
  function()
    eq(#main(), base + 3, "turned on again: slots for the planners already carried")
    -- Empty slots with a filter can't take just any item, so they don't count as room.
    main().clear()
    main().insert("blueprint")
  end,
  function()
    eq(#main(), base + 1, "one planner: one extra slot")
    main().clear()
    main().set_filter(1, "iron-plate")
    main().insert({ name = "stone", count = 50 * base })
  end,
  function()
    eq(#main(), base + 1, "only a filtered slot is empty: the extra slot stays")
    eq(stone(), 50 * base, "and no stone is lost")
    main().set_filter(1, nil)
    main().remove({ name = "stone", count = 50 })
  end,
  function()
    eq(#main(), base, "filter cleared: the extra slot goes")
    -- A new blueprint, while robots keep bringing items.
    fill()
    p.cursor_stack.set_stack({ name = "blueprint", quality = "rare" })
  end,
  function()
    eq(#main(), base + 1, "a new planner in the cursor of a player with a full inventory: a slot to put it in")
    eq(main().insert({ name = "stone", count = 50 }), 0, "and other items can't take that slot")
    eq(p.clear_cursor(), true, "so the planner can be put away")
  end,
  function()
    eq(main().get_item_count({ name = "blueprint", quality = "rare" }), 1, "and it's in the inventory")
    eq(#main(), base + 1, "with no more than its own slot")
    -- A second one of the same kind, since the game sorts the inventory. Stone keeps coming.
    p.cursor_stack.set_stack({ name = "blueprint", quality = "rare" })
    flood = true
  end,
  function()
    eq(#main(), base + 2, "a second planner while stone keeps coming: one more slot")
  end,
  function()
    eq(#main(), base + 2, "and no more than that later on")
    eq(p.clear_cursor(), true, "and it can be put away")
  end,
  function()
    eq(#main(), base + 2, "put away: still one slot for each")
    eq(stone(), 50 * base, "and no extra stone came in")
    flood = false
    main().remove({ name = "blueprint", quality = "rare", count = 1 })
  end,
  function()
    eq(#main(), base + 1, "one of them removed: its slot goes")
    -- Stone takes the planner's slot within one tick.
    main().remove({ name = "blueprint", quality = "rare", count = 1 })
    fill()
    p.cursor_stack.set_stack("blueprint-book")
  end,
  function()
    eq(#main(), base + 2, "the extra slot holds stone: another one for the planner in the cursor")
    eq(main().insert({ name = "stone", count = 50 }), 0, "and stone can't take that one")
    p.cursor_stack.clear()
  end,
  function()
    eq(#main(), base + 1, "the planner is gone: its slot goes")
    p.cursor_stack.set_stack("blueprint-book")
  end,
  function()
    set(false)
  end,
  function()
    eq(#main(), base + 2, "turned off with a planner in the cursor: its slot stays, since the inventory is full")
    eq(p.clear_cursor(), true, "and the planner can be put away")
    set(true)
  end,
  function()
    main().remove("blueprint-book")
    main().remove({ name = "stone", count = 100 })
  end,
  function()
    eq(#main(), base, "with room again: no extra slots")
    main().remove({ name = "stone", count = 50 })
    p.cursor_stack.set_stack("blueprint")
  end,
  function()
    eq(#main(), base + 1, "a planner in the cursor with room in the inventory: one slot")
    fill()
  end,
  function()
    eq(main().insert({ name = "stone", count = 50 }), 0, "the room is gone: a slot is kept for the planner")
    eq(p.clear_cursor(), true, "which can be put away")
    main().remove("blueprint")
    main().remove({ name = "stone", count = 150 })
  end,
  function()
    eq(#main(), base, "emptied: no extra slots")
    fill()
    p.set_controller({ type = defines.controllers.remote, position = { 5, 5 }, surface = s })
    p.cursor_stack.set_stack("blueprint")
  end,
  function()
    eq(#main(), base + 1, "in remote view with a full inventory and a planner in the cursor: one slot")
    flood = true
  end,
  function()
    eq(#main(), base + 1, "stone took it: no more slots in remote view")
    flood = false
    p.set_controller({ type = defines.controllers.character, character = p.character })
  end,
  function()
    eq(#main(), base + 2, "back from remote view: a slot for the planner")
    eq(p.clear_cursor(), true, "and it can be put away")
    main().remove("blueprint")
    main().remove({ name = "stone", count = 100 })
  end,
  function()
    eq(#main(), base, "emptied again: no extra slots")
    fill()
    p.cursor_stack.set_stack("deconstruction-planner")
    p.cursor_stack_temporary = true
  end,
  function()
    eq(#main(), base, "a temporary planner and a full inventory: no slot")
    -- What a click on the quickbar does: the planner isn't temporary any more.
    p.cursor_stack_temporary = false
    remote.call("friday-facts-test-hook", "quick_bar_clicked", p)
  end,
  function()
    eq(#main(), base + 1, "put in the quickbar: a slot for it")
    eq(p.clear_cursor(), true, "and it can be put away")
    main().remove("deconstruction-planner")
    main().remove({ name = "stone", count = 50 })
  end,
  function()
    eq(#main(), base, "and emptied once more: no extra slots")
    -- Slots go while the player holds something that goes back to the last one.
    main().clear()
    p.cursor_stack.set_stack("blueprint")
  end,
  function()
    eq(p.hand_location.slot, base + 1, "a planner in the cursor goes back to the last slot")
    set(false)
  end,
  function()
    eq(#main(), base, "turned off with room: that slot goes")
    eq(p.clear_cursor(), true, "and the planner can still be put away")
    set(true)
    p.cursor_stack.clear()
    main().clear()
    main().insert({ name = "blueprint", count = 2 })
  end,
  function()
    fill()
    p.cursor_stack.set_stack("blueprint")
  end,
  function()
    eq(#main(), base + 3, "two planners, one more in the cursor and a full inventory: 3 slots")
    eq(p.hand_location.slot, base + 3, "and the one in the cursor goes back to the last one")
    main().remove({ name = "blueprint", count = 1 })
  end,
  function()
    eq(#main(), base + 2, "one of them removed: its slot goes")
    flood = true
  end,
  function()
    main().remove({ name = "blueprint", count = 1 })
  end,
  function()
    flood = false
    eq(#main(), base + 1, "the other one removed while stone keeps coming: its slot goes too")
    eq(p.clear_cursor(), true, "and the one in the cursor can be put away")
    eq(stone(), 50 * base, "and no extra stone came in")
  end,
  function()
    eq(#main(), base + 1, "put away: one slot for it")
    p.cursor_stack.clear()
    main().clear()
    main().insert("blueprint")
  end,
  function()
    -- What a click on the last slot does.
    p.cursor_stack.set_stack({ name = "stone", count = 50 })
    p.hand_location = { inventory = defines.inventory.character_main, slot = base + 1 }
    main().remove("blueprint")
  end,
  function()
    eq(#main(), base, "stone from the last slot in the cursor, and that slot goes")
    eq(p.clear_cursor(), true, "and the stone can still be put away")
    eq(stone(), 50, "and it's in the inventory")
    main().clear()
    fill()
    main().remove({ name = "stone", count = 50 })
    p.character.character_inventory_slots_bonus = 10 -- as another mod would
    main().insert({ name = "blueprint", count = 2 })
  end,
  function()
    eq(#main(), base + 12, "with 10 slots from another mod: 2 more for 2 planners")
    p.force.character_inventory_slots_bonus = p.force.character_inventory_slots_bonus + 20 -- as research would
    main().remove({ name = "blueprint", count = 1 })
  end,
  function()
    eq(extra(), 1, "research and one planner less: only that planner's slot goes")
    eq(#main(), base + 31, "and the other bonuses are untouched")
    p.set_controller({ type = defines.controllers.remote, position = { 5, 5 }, surface = s })
    p.cursor_stack.set_stack("blueprint")
  end,
  function()
    eq(extra(), 2, "in remote view with a planner in the cursor: a slot for it")
    p.cursor_stack.clear()
    p.set_controller({ type = defines.controllers.character, character = p.character })
  end,
  function()
    eq(extra(), 1, "back from remote view: as before")
    -- What mods that swap characters do: a new one with the old one's bonus and items.
    local old, new = p.character, new_character()
    new.character_inventory_slots_bonus = old.character_inventory_slots_bonus
    for i = 1, #old.get_main_inventory() do new.get_main_inventory()[i].swap_stack(old.get_main_inventory()[i]) end
    p.set_controller({ type = defines.controllers.character, character = new })
    old.destroy()
  end,
  function()
    eq(#main(), base + 31, "swapped to a copy of the character: no slots added twice")
    -- As another mod would, with a fixed number.
    p.character.character_inventory_slots_bonus = 4
  end,
  function()
    eq(#main(), base + 25, "another mod sets the character's bonus to 4: this feature's slot isn't affected")
    for _, name in ipairs(PLANNERS) do main().insert(name) end
  end,
  function()
    fill()
    before = { slots = #main(), stone = stone(), ground = on_ground() }
    eq(main().count_empty_stacks(), 0, "about to die with a full inventory of " .. before.slots .. " slots")
    p.character.die()
  end,
  function()
    eq(corpse.stone, before.stone, "died: the corpse has all the stone")
    eq(corpse.planners, 5, "and all the planners")
    eq(on_ground(), before.ground, "and nothing is on the ground")
    eq(p.character ~= nil, true, "respawned")
    eq(extra(), main().get_item_count("blueprint"), "the new character has no extra slots")
    main().insert("blueprint")
  end,
  function()
    eq(extra(), 1, "a planner for the new character: one extra slot")
    -- On another team, whose level is its own.
    fill()
    before = { force = p.force, stone = stone(), ground = on_ground() }
    p.force = game.create_force("friday-facts-other")
  end,
  function()
    eq(extra(), 1, "on another team: that team gets the slot")
    eq(before.force.technologies["friday-facts-planner-slots"].level, 1, "and the old team loses it")
    eq(stone() + on_ground() - before.ground, before.stone, "and no stone is lost, since what didn't fit is on the ground")
  end,
}

-- A player's death ends the game on this save, so this keeps it going and has them respawn.
script.on_event(defines.events.on_player_died, function()
  for _, e in pairs(s.find_entities_filtered({ type = "character-corpse" })) do
    local inventory = e.get_inventory(defines.inventory.character_corpse)
    corpse = { stone = inventory.get_item_count("stone"), planners = 0 }
    for _, name in ipairs(PLANNERS) do corpse.planners = corpse.planners + inventory.get_item_count(name) end
  end
  game.set_game_state({ game_finished = false, can_continue = true })
  p.ticks_to_respawn = 1
end)

-- MU Locomotives: the fuel of the locomotive that faces the other way goes down every tick while someone
-- looks at it, as it does in the one that pushes. Runs after the steps.
local WATCH_TICKS = 40
local engines
local changes = {}
local function fuel(engine)
  local burner = engine.burner
  return burner.inventory.get_item_count("coal") * 4e6 + burner.remaining_burning_fuel
end

local function watch_setup()
  remote.call("friday-facts-test-hook", "set", "friday-facts-mu-locomotives", true)
  s = game.create_surface("friday-facts-mu", { width = 400, height = 64 })
  s.generate_with_lab_tiles = true
  s.request_to_generate_chunks({ 0, 0 }, 6)
  s.force_generate_chunk_requests()
  for x = -149, 149, 2 do
    s.create_entity({ name = "straight-rail", position = { x, 1 }, direction = defines.direction.east, force = p.force })
  end
  local stop = s.create_entity({
    name = "train-stop", position = { 145, 3 }, direction = defines.direction.east, force = p.force,
  })
  stop.backer_name = "friday-facts-mu"
  local cars = {}
  for i, name in ipairs({ "locomotive", "cargo-wagon", "cargo-wagon", "locomotive" }) do
    cars[i] = s.create_entity({
      name = name, position = { 21 - 7 * i, 1 }, force = p.force,
      direction = i == 4 and defines.direction.west or defines.direction.east,
    })
  end
  engines = { pushing = cars[1], helping = cars[4] }
  for _, engine in pairs(engines) do engine.insert({ name = "coal", count = 50 }) end
  p.teleport({ -7, 4 }, s)
  cars[1].train.schedule = { current = 1, records = { { station = stop.backer_name } } }
  cars[1].train.manual_mode = false
end

local last_fuel
-- What happens at the start of each part of WATCH_TICKS ticks, and what must be true at its end.
local parts = {
  { "nobody looks" },
  { "its window is open", function() p.opened = engines.helping end, true },
  { "the window is closed", function() p.opened = nil end },
  { "the mouse is over it", function() p.update_selected_entity(engines.helping.position) end, true },
}
-- With too many fuels for any copies, the feature must do nothing.
if not prototypes.item["friday-facts-mu-1-coal"] then
  parts = { { "no copies" } }
end
local function watch(tick)
  if tick == 0 then return watch_setup() end
  local part, at = parts[math.floor(tick / WATCH_TICKS) + 1], tick % WATCH_TICKS
  local n = part and changes[part[1]] or 0
  if at == 1 and part[2] then part[2]() end
  if at == 6 then last_fuel, n = fuel(engines.helping), 0 end -- after a few ticks to get going
  if at > 6 then
    local now = fuel(engines.helping)
    if now < last_fuel then n = n + 1 end
    last_fuel = now
  end
  changes[part[1]] = n
  if at == WATCH_TICKS - 1 then
    if part[1] == "no copies" then
      eq(engines.pushing.train.speed ~= 0, true, "MU: too many fuels: the train drives")
      eq(engines.helping.burner.inventory.get_item_count("coal"), 50, "MU: too many fuels: the locomotive that faces the other way lights no coal")
    elseif part[3] then
      eq(n, WATCH_TICKS - 7, "MU: " .. part[1] .. ": its fuel goes down every tick")
    else
      eq(n <= 1, true, "MU: " .. part[1] .. ": its fuel goes down now and then (" .. n .. " times)")
    end
  end
end

local ticks = 0
script.on_event(defines.events.on_tick, function()
  p = game.players[1]
  s = p.physical_surface
  local step = steps[ticks / STEP_TICKS + 1]
  ticks = ticks + 1
  if flood then main().insert({ name = "stone", count = 50 }) end
  if step then
    local good, err = pcall(step)
    if not good then
      say("FAIL error: " .. tostring(err))
      ok = false
    end
  end
  local after = ticks - #steps * STEP_TICKS
  if after >= 0 and after < #parts * WATCH_TICKS then
    local good, err = pcall(watch, after)
    if not good then
      say("FAIL error: " .. tostring(err))
      ok = false
    end
    if after == #parts * WATCH_TICKS - 1 then say(ok and "RESULT PASS" or "RESULT FAIL") end
  end
end)
