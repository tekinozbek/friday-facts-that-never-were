-- Checks the planner's "Dead tree" filter, the empty-drill marking, Keep Ingredients (in
-- keep-ingredients.lua) and MU Locomotives (in mu-locomotives.lua), builds powered inserters on Nauvis, lets them run until each has dropped or
-- inserted an item, then has construction robots deconstruct them and checks what came back. With Space Age, it does the same on space platforms.
-- Results go to script-output/friday-facts-test.txt and the log; the last line is "RESULT PASS" or
-- "RESULT FAIL".

local keep_ingredients = require("keep-ingredients")
local mu_locomotives = require("mu-locomotives")

local OUT = "friday-facts-test.txt"
local RUN_TICKS, DECON_TICKS, OFF_TICKS = 300, 1800, 1800

local lines = {}
local ok = true
local function say(s)
  lines[#lines + 1] = s
  log(s)
  helpers.write_file(OUT, table.concat(lines, "\n") .. "\n")
end
local function check(cond, what)
  say((cond and "PASS " or "FAIL ") .. what)
  if not cond then ok = false end
end

local s, state
local function make(name, x, y, extra)
  local spec = { name = name, position = { x, y }, force = "player" }
  for k, v in pairs(extra or {}) do spec[k] = v end
  local e = s.create_entity(spec)
  assert(e, "could not place " .. name .. " at " .. x .. "," .. y)
  return e
end

local function ground_items(pos)
  local n = 0
  for _, e in pairs(s.find_entities_filtered({ name = "item-on-ground", position = pos, radius = 0.6 })) do
    n = n + e.stack.count
  end
  return n
end

-- An inserter with a chest of plates at its pickup position; into_chest also puts a chest at its
-- drop position, otherwise it drops onto the ground. quality (default "normal") is the plates' quality.
local function inserter_case(x, y, into_chest, quality)
  local ins = make("inserter", x, y)
  local src = make("wooden-chest", ins.pickup_position.x, ins.pickup_position.y)
  src.insert({ name = "iron-plate", count = 50, quality = quality or "normal" })
  local dst = into_chest and make("wooden-chest", ins.drop_position.x, ins.drop_position.y) or nil
  return { src = src, ins = ins, unit = ins.unit_number, drop = { x = ins.drop_position.x, y = ins.drop_position.y }, dst = dst }
end

local NORMAL = { name = "iron-plate", quality = "normal" }
local UNCOMMON = { name = "iron-plate", quality = "uncommon" }

-- Plates in each robot-mined inserter's mining result, by unit number. This mod depends on the pack,
-- so the pack's handler has already moved the dropped plate into the buffer when this one runs. The
-- plate in the inserter's hand is never in the buffer: the game gives it to the robot separately.
local mined = { robot = 0, buffers = {} }
script.on_event(defines.events.on_robot_mined_entity, function(e)
  mined.robot = mined.robot + 1
  if e.entity.valid and e.entity.unit_number then
    mined.buffers[e.entity.unit_number] = {
      normal = e.buffer.get_item_count(NORMAL),
      uncommon = e.buffer.get_item_count(UNCOMMON),
    }
  end
end)

local function setup()
  s = game.surfaces.nauvis
  s.request_to_generate_chunks({ 0, 0 }, 3)
  s.force_generate_chunk_requests()
  local tiles = {}
  for x = -20, 30 do for y = -65, 20 do tiles[#tiles + 1] = { name = "grass-1", position = { x, y } } end end
  s.set_tiles(tiles)
  for _, e in pairs(s.find_entities_filtered({ area = { { -20, -65 }, { 30, 20 } } })) do
    if e.type ~= "character" then e.destroy() end
  end

  make("substation", 1, 1)
  local src = make("electric-energy-interface", 4, 4)
  src.power_production = 1e8
  src.electric_buffer_size = 1e10
  src.energy = 1e10
  local port = make("roboport", -4, -4)
  port.get_inventory(defines.inventory.roboport_robot).insert({ name = "construction-robot", count = 30 })
  port.energy = port.electric_buffer_size or 0
  local storage = make("storage-chest", -4.5, 1.5)

  state = {
    storage = storage,
    ground = inserter_case(5.5, -4.5, false),
    chest = inserter_case(8.5, -4.5, true),
    quality = inserter_case(2.5, -4.5, false, "uncommon"),
    off = inserter_case(-1.5, 5.5, false),
    upgrade = inserter_case(5.5, 8.5, false),
  }
  local u = state.upgrade
  u.surface, u.position, u.id = s, u.ins.position, { name = "stone-brick", quality = "normal" }
  u.src.clear_items_inside()
  u.src.insert({ name = "stone-brick", count = 50 })
  storage.insert({ name = "fast-inserter", count = 1 })
  storage.insert({ name = "electric-mining-drill", count = 2 }) -- to rebuild the ones that are destroyed
end

-- Uses a planner on a row of trees, a rock and a chest with each filter, then clears them.
local function planner_case()
  local area = { { -20, 11 }, { 20, 18 } }
  local dead = { "dead-dry-hairy-tree", "dead-grey-trunk", "dead-tree-desert", "dry-hairy-tree", "dry-tree", "friday-facts-dead_oak" }
  local living = { "friday-facts-deadly-oak", "tree-01", "tree-05", "tree-09-red" }
  local names = { "big-rock", "wooden-chest" }
  for _, list in pairs({ dead, living }) do for _, name in ipairs(list) do names[#names + 1] = name end end
  local entities = {}
  for i, name in ipairs(names) do entities[name] = make(name, -18 + i * 3, 14) end
  local inventory = game.create_inventory(1)
  inventory.insert("deconstruction-planner")
  local planner = inventory[1]

  local function marked()
    planner.deconstruct_area({ surface = s, force = "player", area = area })
    local got = {}
    for name, e in pairs(entities) do
      if e.to_be_deconstructed() then
        got[#got + 1] = name
        e.cancel_deconstruction("player")
      end
    end
    table.sort(got)
    return table.concat(got, ",")
  end

  if not settings.startup["friday-facts-dead-tree-filter"].value then
    planner.entity_filters = { "tree-01" }
    local got = marked()
    check(select(2, got:gsub(",", "")) == #dead + #living - 1, "with Dead Tree Filter off, \"Tree\" marks every tree (" .. got .. ")")
    inventory.destroy()
    for _, e in pairs(entities) do e.destroy() end
    return
  end
  planner.entity_filters = { "dead-tree-desert" }
  local got = marked()
  check(got == table.concat(dead, ","), "\"Dead tree\" filter marks the dead trees and nothing else (" .. got .. ")")
  planner.entity_filters = { "tree-01" }
  got = marked()
  check(got == table.concat(living, ","), "\"Tree\" filter marks the living trees and nothing else (" .. got .. ")")
  planner.entity_filters = {}
  planner.trees_and_rocks_only = true
  got = marked()
  check(not got:find("wooden-chest", 1, true) and select(2, got:gsub(",", "")) == #dead + #living,
    "\"Trees/rocks only\" still marks every tree and the rock (" .. got .. ")")

  inventory.destroy()
  for _, e in pairs(entities) do e.destroy() end
end

-- Mining drills on small ore patches, each with a chest at its drop position. The first one runs dry
-- while the setting is still off; the others have enough ore to run dry after it is turned on.
local SETTING = "friday-facts-mark-empty-drills"
local marks, marked_at = {}, {}
script.on_event(defines.events.on_marked_for_deconstruction, function(e)
  if e.entity.type == "mining-drill" then
    local unit = e.entity.unit_number
    marks[unit] = (marks[unit] or 0) + 1
    marked_at[unit] = e.tick
  end
end)

local function drill_case(name, x, y, ores)
  for _, ore in pairs(ores) do
    make(ore[1], x + ore[2], y + ore[3], { amount = ore[4] })
  end
  local drill = make(name, x, y)
  local chest
  if name ~= "pumpjack" then chest = make("wooden-chest", drill.drop_position.x, drill.drop_position.y) end
  return { drill = drill, unit = drill.unit_number, chest = chest }
end

-- Two electric drills side by side with sulfuric acid coming in on the left, so that the right one
-- gets its acid through the left one. A drill has no pipe connections until it covers ore that needs
-- fluid, so the left one always starts with some, which runs out just before the setting is turned on.
local function acid_row(x, y, left_ores, right_ores)
  local source = make("infinity-pipe", x - 2, y)
  source.set_infinity_pipe_filter({ name = "sulfuric-acid", percentage = 1, mode = "at-least" })
  return drill_case("electric-mining-drill", x, y, left_ores), drill_case("electric-mining-drill", x + 3, y, right_ores), source
end

-- Pipes around the left drill of a row, so that the right one doesn't need it.
local function acid_way_around(x, y)
  for _, p in ipairs({ { -2, 1 }, { -2, 2 }, { -1, 2 }, { 0, 2 }, { 1, 2 }, { 2, 2 }, { 3, 2 } }) do
    make("pipe", x + p[1], y + p[2])
  end
end

local function acid_setup()
  local d = state.drills
  make("substation", 1, -16)
  make("substation", 1, -33)
  local first, few, plenty = { "uranium-ore", -2, -1, 1 }, { "uranium-ore", 2, 0, 3 }, { "uranium-ore", 2, 0, 5000 }
  d.acid_kept, d.acid_kept_user = acid_row(4.5, -11.5, { first }, { plenty })
  d.acid_dry_left, d.acid_dry_right = acid_row(4.5, -20.5, { first }, { few })
  d.acid_user, d.acid_end = acid_row(4.5, -25.5, { { "uranium-ore", -2, -1, 5000 } }, { { "uranium-ore", 2, 0, 1 } })
  d.acid_loop, d.acid_loop_user = acid_row(4.5, -30.5, { first }, { plenty })
  acid_way_around(4.5, -30.5)
  d.acid_orphan, d.acid_orphan_user = acid_row(-5.5, -11.5, { first }, { plenty })
  d.burner = drill_case("burner-mining-drill", -5, -34, { { "uranium-ore", 0.5, 0.5, 10 } })
  d.offset = drill_case("friday-facts-offset-drill", -5.5, -20.5, { { "iron-ore", 0, -6, 6 } })

  make("substation", 1, -48)
  make("substation", -14, -48)
  d.acid_attacked, d.acid_attacked_user = acid_row(4.5, -38.5, { first }, { plenty })
  d.acid_upgraded, d.acid_upgraded_user = acid_row(4.5, -43.5, { first }, { few })
  d.acid_rerouted, d.acid_rerouted_user = acid_row(4.5, -48.5, { first }, { plenty })
  -- The pipe to the left drill of this one is already gone when the setting is turned on.
  d.acid_paused, d.acid_paused_user, d.acid_paused_source = acid_row(20.5, -38.5, { first }, { plenty })
  -- An underground pipe between the two drills, whose far end is destroyed before that.
  make("infinity-pipe", 18.5, -43.5).set_infinity_pipe_filter({ name = "sulfuric-acid", percentage = 1, mode = "at-least" })
  d.acid_underground = drill_case("electric-mining-drill", 20.5, -43.5, { first })
  make("pipe-to-ground", 22.5, -43.5, { direction = defines.direction.west })
  d.underground_end = make("pipe-to-ground", 26.5, -43.5, { direction = defines.direction.east })
  d.acid_underground_user = drill_case("electric-mining-drill", 28.5, -43.5, { { "uranium-ore", 1, 0, 5000 } })
  make("substation", 27, -40)
  -- A pipe between the two drills, which is taken away while the left one waits.
  make("infinity-pipe", 18.5, -53.5).set_infinity_pipe_filter({ name = "sulfuric-acid", percentage = 1, mode = "at-least" })
  d.acid_cut = drill_case("electric-mining-drill", 20.5, -53.5, { first })
  d.acid_cut_pipe = make("pipe", 22.5, -53.5)
  d.acid_cut_user = drill_case("electric-mining-drill", 24.5, -53.5, { { "uranium-ore", 1, 0, 5000 } })
  -- The left drill is destroyed while it waits, and built again.
  d.acid_rebuilt, d.acid_rebuilt_user = acid_row(20.5, -48.5, { first }, { { "uranium-ore", 2, 0, 5 } })
  make("substation", 17, -40)
  make("substation", 17, -51)
  -- A steam drill without a pipe for acid can't mine uranium.
  d.steam_uranium = drill_case("friday-facts-steam-drill", -14.5, -55.5, { { "uranium-ore", 0, 0, 10 } })
  -- The acid comes straight from a pumpjack.
  make("friday-facts-acid-geyser", -10.5, -43.5, { amount = 3000000 })
  make("pumpjack", -10.5, -43.5, { direction = defines.direction.east })
  for _, p in ipairs({ { -8.5, -42.5 }, { -8.5, -43.5 }, { -7.5, -43.5 } }) do make("pipe", p[1], p[2]) end
  d.acid_pumped = drill_case("electric-mining-drill", -5.5, -43.5, { first })
  d.acid_pumped_user = drill_case("electric-mining-drill", -2.5, -43.5, { { "uranium-ore", 1, 0, 5000 } })
  -- Two drills that run on steam, which the right one gets through the left one.
  local steam = make("infinity-pipe", -7.5, -50.5)
  steam.set_infinity_pipe_filter({ name = "steam", percentage = 1, temperature = 165, mode = "at-least" })
  d.steam = drill_case("friday-facts-steam-drill", -5.5, -50.5, { { "iron-ore", -2, 0, 1 } })
  d.steam_user = drill_case("friday-facts-steam-drill", -2.5, -50.5, { { "iron-ore", 2, 0, 5000 } })
  d.burner_cancelled = drill_case("burner-mining-drill", -13, -34, { { "uranium-ore", 0.5, 0.5, 10 }, { "uranium-ore", -0.5, 0.5, 10 } })
end

local function drills_setup()
  check(settings.global[SETTING].value == false, "marking empty drills is off by default")
  make("substation", -9, 12)
  make("substation", 7, 12)
  state.drills = {
    early = drill_case("electric-mining-drill", -16.5, 15.5, { { "iron-ore", 0, 0, 1 } }),
    last = drill_case("electric-mining-drill", -10.5, 15.5, { { "iron-ore", -1, 0, 3 }, { "iron-ore", 1, 0, 3 } }),
    -- Two drills whose areas overlap, sharing one patch.
    left = drill_case("electric-mining-drill", -4.5, 15.5, { { "copper-ore", 2, 0, 4 }, { "copper-ore", 1, 0, 4 } }),
    right = drill_case("electric-mining-drill", -1.5, 15.5, {}),
    rich = drill_case("electric-mining-drill", 4.5, 15.5, { { "iron-ore", 0, 0, 4 }, { "iron-ore", 1, 0, 5000 } }),
    oil = drill_case("pumpjack", 16.5, 15.5, {
      { "crude-oil", 0, 0, prototypes.entity["crude-oil"].minimum_resource_amount + 5 } }),
  }
  local filtered = drill_case("burner-mining-drill", 11, 15, { { "iron-ore", -0.5, 0.5, 2 }, { "copper-ore", 0.5, 0.5, 50 } })
  filtered.drill.insert({ name = "coal", count = 5 })
  filtered.drill.mining_drill_filter_mode = "whitelist"
  filtered.drill.set_filter(1, "iron-ore")
  state.drills.filtered = filtered
  acid_setup()
end

local function drills_turn_on()
  local d = state.drills
  check(d.early.drill.status == defines.entity_status.no_minable_resources, "first drill ran dry with the setting off")
  check(next(marks) == nil, "no drill is marked with the setting off")
  d.acid_paused_source.destroy()
  game.forces.player.create_ghost_on_entity_death = true
  d.underground_end.die("enemy")
  remote.call("friday-facts-test-hook", "set", SETTING, true)
  check(marks[d.early.unit] == 1, "turning the setting on marks the drill that was already empty")
  check(marks[d.burner.unit] == 1, "a burner drill with only uranium under it counts as empty")
  check(marks[d.acid_end.unit] == 1, "an empty drill at the end of an acid row is marked")
  check(marks[d.acid_loop.unit] == 1, "an empty drill is marked when the acid has another way around")
  check(not marks[d.acid_kept.unit] and not marks[d.acid_orphan.unit] and not marks[d.acid_dry_left.unit], "empty drills passing on acid are not marked")
  d.acid_orphan_user.drill.destroy()
  local n = 0
  for _ in pairs(marks) do n = n + 1 end
  check(marks[d.steam_uranium.unit] == 1, "a steam drill without a pipe for acid counts as empty on uranium")
  check(n == 6, "turning the setting on marks no other drill (" .. n .. " marked)")

  -- The robots build these again.
  d.acid_attacked_user.drill.die("enemy")
  d.acid_rebuilt.drill.die("enemy")
  check(#s.find_entities_filtered({ type = "entity-ghost" }) == 3, "all three left a ghost")
  d.acid_cut_pipe.destroy()
  local old = d.acid_upgraded.drill
  d.acid_upgraded.drill = make("electric-mining-drill", old.position.x, old.position.y,
    { quality = "uncommon", direction = old.direction, fast_replace = true })
  d.acid_upgraded.unit = d.acid_upgraded.drill.unit_number
  check(not old.valid, "the empty drill \"acid_upgraded\" was replaced")
  acid_way_around(4.5, -48.5)
  local burner = d.burner_cancelled.drill
  burner.cancel_deconstruction("player")
  s.find_entities_filtered({ name = "uranium-ore", area = burner.mining_area })[1].deplete()
end

script.on_event(defines.events.on_robot_built_entity, function(e)
  if e.entity.position.x == 20.5 and e.entity.position.y == -48.5 then state.rebuilt = true end
end)

-- An acid drill holds 200 and has mined for the whole test, so anything much less means it was cut off.
local function drills_after()
  local d = state.drills
  for _, name in ipairs({ "early", "last", "left", "right", "offset", "burner",
    "acid_dry_left", "acid_dry_right", "acid_end", "acid_loop", "acid_orphan", "acid_upgraded", "acid_upgraded_user" }) do
    check(marks[d[name].unit] == 1 and not d[name].drill.valid, "empty drill \"" .. name .. "\" was marked once and picked up ("
      .. (marks[d[name].unit] or 0) .. " at " .. tostring(marked_at[d[name].unit]) .. ")")
  end
  for _, name in ipairs({ "rich", "filtered", "oil", "acid_kept", "acid_kept_user", "acid_user", "acid_loop_user",
    "acid_rerouted_user", "acid_pumped_user", "steam_user" }) do
    check(not marks[d[name].unit] and d[name].drill.valid, "drill \"" .. name .. "\" with resources left was not marked")
  end
  for _, name in ipairs({ "acid_attacked", "acid_pumped", "steam" }) do
    check(not marks[d[name].unit] and d[name].drill.valid, "empty drill \"" .. name .. "\" is still needed and was not marked")
  end
  check(marks[d.burner_cancelled.unit] == 1 and d.burner_cancelled.drill.valid
    and not d.burner_cancelled.drill.to_be_deconstructed(), "a cancelled order stays cancelled when ore the drill can't mine runs out")
  d.acid_attacked_user.drill = s.find_entity("electric-mining-drill", { 7.5, -38.5 })
  check(d.acid_attacked_user.drill ~= nil, "robots rebuilt the destroyed uranium drill")
  check(d.steam_user.drill.status == defines.entity_status.working, "drill \"steam_user\" still gets steam and works")
  for _, name in ipairs({ "acid_kept_user", "acid_user", "acid_loop_user", "acid_attacked_user", "acid_pumped_user" }) do
    check(d[name].drill.get_fluid_count("sulfuric-acid") > 198 and d[name].drill.status == defines.entity_status.working,
      "drill \"" .. name .. "\" still gets acid and works (" .. d[name].drill.get_fluid_count("sulfuric-acid") .. ")")
  end
  check(marked_at[d.acid_dry_left.unit] == marked_at[d.acid_dry_right.unit],
    "drills in a dry uranium patch are marked together, when the last one runs dry")
  check(d.rich.chest.get_item_count("iron-ore") > 0, "drill \"rich\" was mining")
  check(d.filtered.chest.get_item_count("iron-ore") == 2 and d.filtered.chest.get_item_count("copper-ore") == 0,
    "drill \"filtered\" ran out of the ore in its filter")
  local oil = s.find_entities_filtered({ name = "crude-oil", area = d.oil.drill.mining_area })[1]
  check(oil and oil.amount == oil.prototype.minimum_resource_amount, "drill \"oil\" reached the well's minimum yield")
  local iron = d.offset.chest.get_item_count("iron-ore") + d.early.chest.get_item_count("iron-ore") + d.last.chest.get_item_count("iron-ore")
  local copper = d.left.chest.get_item_count("copper-ore") + d.right.chest.get_item_count("copper-ore")
  local stored_iron, stored_copper = state.storage.get_item_count("iron-ore"), state.storage.get_item_count("copper-ore")
  check(iron + stored_iron == 13, "no iron ore was lost with the drills (" .. iron .. " in chests, " .. stored_iron .. " in storage)")
  check(copper + stored_copper == 8, "no copper ore was lost with the drills (" .. copper .. " in chests, " .. stored_copper .. " in storage)")
end

-- Space Age only: planet-only recipes in assemblers on Nauvis and a platform, and buildings that
-- must still be refused where the game doesn't allow them.
local function surfaces_setup()
  if not script.active_mods["space-age"] then
    say("SKIP Craft Anywhere: needs SPACE_AGE=1")
    return
  end
  local limited = {}
  for name, recipe in pairs(prototypes.recipe) do
    if recipe.surface_conditions and #recipe.surface_conditions > 0 then limited[#limited + 1] = name end
  end
  if not settings.startup["friday-facts-craft-anywhere"].value then
    check(#limited > 0, "with Craft Anywhere off, recipes keep their surface conditions (" .. #limited .. ")")
    return
  end
  check(#limited == 0, "no recipe has surface conditions (" .. table.concat(limited, ",") .. ")")

  local force = game.forces.player
  local platform = force.create_space_platform({ name = "test", planet = "nauvis", starter_pack = "space-platform-starter-pack" })
  platform.apply_starter_pack()
  local space = platform.surface
  local tiles = {}
  for x = 10, 30 do for y = 10, 30 do tiles[#tiles + 1] = { name = "space-platform-foundation", position = { x, y } } end end
  space.set_tiles(tiles)

  state.crafts = {}
  local function craft(surface, x, y, recipe)
    force.recipes[recipe].enabled = true
    local power = surface.create_entity({ name = "electric-energy-interface", position = { x + 4, y }, force = force })
    power.power_production, power.electric_buffer_size, power.energy = 1e8, 1e10, 1e10
    surface.create_entity({ name = "substation", position = { x + 4, y + 3 }, force = force })
    local machine = surface.create_entity({ name = "assembling-machine-3", position = { x, y }, force = force })
    machine.set_recipe(recipe)
    for _, i in pairs(prototypes.recipe[recipe].ingredients) do machine.insert({ name = i.name, count = i.amount }) end
    state.crafts[#state.crafts + 1] = { machine = machine, what = recipe .. " on " .. surface.name }
  end
  craft(s, -16.5, -30.5, "biochamber") -- Gleba only
  craft(space, 14.5, 14.5, "recycler") -- Fulgora only

  local vulcanus = game.planets.vulcanus.create_surface()
  vulcanus.request_to_generate_chunks({ 0, 0 }, 1)
  vulcanus.force_generate_chunk_requests()
  tiles = {}
  for x = -10, 10 do for y = -10, 10 do tiles[#tiles + 1] = { name = "volcanic-ash-flats", position = { x, y } } end end
  vulcanus.set_tiles(tiles)
  for _, e in pairs(vulcanus.find_entities_filtered({ area = { { -10, -10 }, { 10, 10 } } })) do e.destroy() end
  local function fits(surface, name, x, y)
    return surface.can_place_entity({ name = name, position = { x, y }, force = force, build_check_type = defines.build_check_type.manual })
  end
  check(fits(space, "assembling-machine-3", 25, 25), "an assembler can be placed on the platform")
  for _, name in ipairs({ "stone-furnace", "wooden-chest", "boiler" }) do
    check(not fits(space, name, 25, 25), name .. " still can't be placed on the platform")
  end
  check(fits(vulcanus, "assembling-machine-3", 0, 0), "an assembler can be placed on Vulcanus")
  for _, name in ipairs({ "biolab", "crusher" }) do
    check(not fits(vulcanus, name, 0, 0), name .. " still can't be placed on Vulcanus")
  end
end

local function surfaces_after()
  for _, c in ipairs(state.crafts or {}) do
    check(c.machine.products_finished >= 1, "crafted " .. c.what .. " (" .. c.machine.products_finished .. ")")
  end
end

-- Space Age only: inserters on a space platform. The platform has no robots; it removes and upgrades
-- entities itself, and what it gets goes to its hub.
local platform_mined = {}
if script.active_mods["space-age"] then
  script.on_event(defines.events.on_space_platform_mined_entity, function(e)
    if e.entity.type == "inserter" then platform_mined[e.entity.unit_number] = true end
  end)
end

local function platform_setup()
  if not script.active_mods["space-age"] then
    say("SKIP Tidy Inserters on a space platform: needs SPACE_AGE=1")
    return
  end
  local force = game.forces.player
  local function platform(name)
    local p = force.create_space_platform({ name = name, planet = "nauvis", starter_pack = "space-platform-starter-pack" })
    p.apply_starter_pack()
    local tiles = {}
    for x = 10, 40 do for y = 10, 30 do tiles[#tiles + 1] = { name = "space-platform-foundation", position = { x, y } } end end
    p.surface.set_tiles(tiles)
    local power = p.surface.create_entity({ name = "electric-energy-interface", position = { 12, 12 }, force = force })
    power.power_production, power.electric_buffer_size, power.energy = 1e8, 1e10, 1e10
    for _, x in ipairs({ 15, 25, 35 }) do p.surface.create_entity({ name = "substation", position = { x, 13 }, force = force }) end
    return p
  end
  -- Each case has its own item, so that the hub shows where every single one went.
  local function case(p, x, item, extra)
    extra = extra or {}
    local surface = p.surface
    local ins = surface.create_entity({ name = extra.name or "inserter", position = { x, 18.5 }, force = force })
    local src = surface.create_entity({ name = "steel-chest", position = ins.pickup_position, force = force })
    src.insert({ name = item, count = 50, quality = extra.quality or "normal" })
    local dst
    if extra.full_chest then
      dst = surface.create_entity({ name = "steel-chest", position = ins.drop_position, force = force })
      dst.insert({ name = "stone", count = 1e6 })
    end
    return { ins = ins, unit = ins.unit_number, src = src, dst = dst, hub = p.hub, surface = surface, position = ins.position,
      drop = { x = ins.drop_position.x, y = ins.drop_position.y }, id = { name = item, quality = extra.quality or "normal" } }
  end
  local p, full, tight = platform("tidy"), platform("tidy-full"), platform("tidy-tight")
  p.hub.insert({ name = "fast-inserter", count = 1 })
  state.space = {
    ground = case(p, 14.5, "iron-plate"),
    quality = case(p, 18.5, "copper-plate", { quality = "uncommon" }),
    chest = case(p, 22.5, "firearm-magazine", { full_chest = true }),
    upgrade = case(p, 26.5, "plastic-bar"),
    off = case(p, 30.5, "sulfur"),
    full = case(full, 14.5, "iron-plate"),
    tight = case(tight, 14.5, "iron-plate"),
  }
  full.hub.insert({ name = "stone", count = 1e6 })
  -- Room for the inserter, but not for its items.
  tight.hub.insert({ name = "inserter", count = 1 })
  tight.hub.insert({ name = "stone", count = 1e6 })
end

-- Where the items of a case are: { taken from its chest, on the ground, in the hub }
local function whereabouts(c)
  local ground = 0
  for _, e in pairs(c.surface.find_entities_filtered({ name = "item-on-ground" })) do
    if e.stack.name == c.id.name and e.stack.quality.name == c.id.quality then ground = ground + e.stack.count end
  end
  return 50 - c.src.get_item_count(c.id), ground, c.hub.get_item_count(c.id)
end

local function platform_running()
  if not state.space then return end
  -- An inserter doesn't pick up for a full chest, so this one gets a half empty magazine by script.
  local stuck = state.space.chest
  stuck.src.remove_item({ name = "firearm-magazine", count = 1 })
  stuck.ins.held_stack.set_stack({ name = "firearm-magazine", ammo = 5 })
  for name, c in pairs(state.space) do
    local held = c.ins.held_stack
    c.held = held.valid_for_read and held.count or 0
    local taken, ground = whereabouts(c)
    local want = c.dst and 0 or 1
    check(c.held >= 1 and ground == want and taken == ground + c.held,
      "platform inserter \"" .. name .. "\" holds an item (" .. c.held .. ") and left " .. want .. " on the ground (" .. ground .. ")")
  end
  for _, name in ipairs({ "ground", "quality", "chest", "full", "tight" }) do state.space[name].ins.order_deconstruction("player") end
  state.space.upgrade.ins.order_upgrade({ target = "fast-inserter", force = "player" })
end

-- An upgrade isn't a removal: the new inserter keeps the held item, and the dropped one stays.
local function upgrade_after(c, who, storage)
  local taken = 50 - c.src.get_item_count(c.id)
  local new = c.surface.find_entities_filtered({ name = "fast-inserter", position = c.position, radius = 0.4 })[1]
  local held = new and new.held_stack.valid_for_read and new.held_stack.count or 0
  local ground = 0
  for _, e in pairs(c.surface.find_entities_filtered({ name = "item-on-ground", position = c.drop, radius = 0.6 })) do ground = ground + e.stack.count end
  check(new and ground == 1 and held == 1 and taken == 2 and storage.get_item_count(c.id) == 0,
    who .. " upgraded an inserter: nothing is lost (" .. taken .. " taken, " .. ground .. " on the ground, " .. held .. " in its hand)")
end

-- With a full hub, the platform can't remove the inserter, but it still empties its hand.
local function platform_make_room()
  if not state.space then return end
  for _, name in ipairs({ "full", "tight" }) do
    local c = state.space[name]
    local taken, ground, hub = whereabouts(c)
    check(c.ins.valid == (name == "full") and taken == 2 and ground == 2 and hub == 0,
      "hub \"" .. name .. "\": both items are on the ground (" .. taken .. " taken, " .. ground .. " on the ground, " .. hub .. " in the hub)")
    c.hub.get_inventory(defines.inventory.hub_main).clear()
  end
end

local function platform_after()
  if not state.space then return end
  for _, name in ipairs({ "ground", "quality", "chest", "full", "tight" }) do
    local c = state.space[name]
    local taken, ground, hub = whereabouts(c)
    check(not c.ins.valid and platform_mined[c.unit], "the platform removed inserter \"" .. name .. "\"")
    check(ground == 0 and hub == taken, "platform inserter \"" .. name .. "\": the hub got all " .. taken
      .. " items (" .. hub .. "), and none are on the ground (" .. ground .. ")")
  end
  local magazine = state.space.chest.hub.get_inventory(defines.inventory.hub_main).find_item_stack("firearm-magazine")
  check(magazine and magazine.ammo == 5, "the half empty magazine is still half empty")
  upgrade_after(state.space.upgrade, "a platform", state.space.upgrade.hub)
end

local function platform_off_after()
  if not state.space then return end
  local c = state.space.off
  local taken, ground, hub = whereabouts(c)
  check(not c.ins.valid and ground == 1 and hub == 0, "with Tidy Inserters off, a platform leaves the dropped item and loses the held one ("
    .. taken .. " taken, " .. ground .. " on the ground, " .. hub .. " in the hub)")
end

local function after_running()
  local g, c, q = state.ground, state.chest, state.quality
  state.ground_before = ground_items(g.drop)
  state.chest_before = c.dst.get_item_count("iron-plate")
  check(state.ground_before == 1, "ground-drop inserter left 1 plate on the ground (" .. state.ground_before .. ")")
  check(g.ins.held_stack.valid_for_read, "ground-drop inserter is holding the next plate")
  check(state.chest_before >= 1, "chest inserter filled its chest (" .. state.chest_before .. ")")
  check(ground_items(c.drop) == 0, "chest inserter left nothing on the ground")
  check(ground_items(q.drop) == 1, "uncommon-plate inserter left 1 plate on the ground (" .. ground_items(q.drop) .. ")")

  g.ins.order_deconstruction("player")
  c.ins.order_deconstruction("player")
  q.ins.order_deconstruction("player")
  state.upgrade.ins.order_upgrade({ target = "fast-inserter", force = "player" })
end

local function after_deconstruction()
  local g, c, q = state.ground, state.chest, state.quality
  check(not g.ins.valid and not c.ins.valid and not q.ins.valid, "robots removed all three inserters")
  check(mined.robot >= 3, "on_robot_mined_entity fired for all three (" .. mined.robot .. ")")
  check(ground_items(g.drop) == 0, "ground-drop inserter: nothing left on the ground")
  check(ground_items(q.drop) == 0, "uncommon-plate inserter: nothing left on the ground")

  local gb, cb, qb = mined.buffers[g.unit], mined.buffers[c.unit], mined.buffers[q.unit]
  check(gb ~= nil and gb.normal == 1, "ground-drop inserter's result: the dropped plate (" .. (gb and gb.normal or "none") .. ")")
  check(cb ~= nil and cb.normal == 0, "chest inserter's result: no plates added (" .. (cb and cb.normal or "none") .. ")")
  check(qb ~= nil and qb.uncommon == 1 and qb.normal == 0,
    "uncommon-plate inserter's result: the dropped uncommon plate, no normal ones (" .. (qb and (qb.uncommon .. "/" .. qb.normal) or "none") .. ")")

  -- Exact totals: every plate that left a source chest is in storage or in the chest inserter's
  -- destination chest, held plates included (a lost or duplicated plate would show here).
  local function taken(case, plate) return 50 - case.src.get_item_count(plate) end
  local normal, uncommon = state.storage.get_item_count(NORMAL), state.storage.get_item_count(UNCOMMON)
  local want = taken(g, NORMAL) + taken(c, NORMAL) - c.dst.get_item_count(NORMAL)
  local want_uncommon = taken(q, UNCOMMON)
  check(normal == want, "storage got exactly " .. want .. " normal plates (" .. normal .. ")")
  check(want_uncommon == 2 and uncommon == want_uncommon, "storage got exactly 2 uncommon plates (" .. uncommon .. ")")
  check(state.storage.get_item_count("inserter") == 4, "storage got all three inserters and the upgraded one")
  upgrade_after(state.upgrade, "a robot", state.storage)
  check(c.dst.get_item_count("iron-plate") >= state.chest_before, "chest inserter: its chest kept its plates")
end

local function tidy_turn_off()
  local o = state.off
  check(settings.global["friday-facts-tidy-inserters"].value == true, "Tidy Inserters is on by default")
  check(ground_items(o.drop) == 1, "the last inserter left 1 plate on the ground")
  remote.call("friday-facts-test-hook", "set", "friday-facts-tidy-inserters", false)
  o.ins.order_deconstruction("player")
  if state.space then state.space.off.ins.order_deconstruction("player") end
end

local function rerouted_after()
  local d = state.drills
  check(marks[d.acid_rerouted.unit] == 1 and not d.acid_rerouted.drill.valid, "an empty drill is marked later when the acid gets another way around")
  local rebuilt = s.find_entity("electric-mining-drill", { 20.5, -48.5 })
  check(not d.acid_rebuilt.drill.valid and not rebuilt and state.rebuilt, "the empty drill \"acid_rebuilt\" was built again, and picked up when the other one ran dry")
  for _, name in ipairs({ "acid_paused", "acid_cut", "acid_underground" }) do
    check(not marks[d[name].unit] and d[name].drill.valid, "empty drill \"" .. name .. "\" was not marked while its pipe was gone")
  end
  check(d.acid_rerouted_user.drill.status == defines.entity_status.working, "drill \"acid_rerouted_user\" still gets acid and works")
end

local function tidy_off_after()
  local o = state.off
  local b = mined.buffers[o.unit]
  check(not o.ins.valid and b ~= nil and b.normal == 0 and ground_items(o.drop) == 1,
    "with Tidy Inserters off, the dropped plate stays on the ground")
end

script.on_event(defines.events.on_tick, function(e)
  keep_ingredients.on_tick(e.tick - 2)
  mu_locomotives.on_tick(e.tick - 2)
  if e.tick == 1 then
    local good, err = pcall(setup)
    if not good then check(false, "setup: " .. tostring(err)); say("RESULT FAIL") end
    good, err = pcall(keep_ingredients.setup, check)
    if not good then check(false, "keep ingredients setup: " .. tostring(err)) end
    good, err = pcall(mu_locomotives.setup, check)
    if not good then check(false, "MU setup: " .. tostring(err)) end
    good, err = pcall(planner_case)
    if not good then check(false, "planner: " .. tostring(err)) end
    good, err = pcall(drills_setup)
    if not good then check(false, "drills setup: " .. tostring(err)) end
    good, err = pcall(surfaces_setup)
    if not good then check(false, "surfaces setup: " .. tostring(err)) end
    good, err = pcall(platform_setup)
    if not good then check(false, "platform setup: " .. tostring(err)) end
  elseif e.tick == 1 + RUN_TICKS and state then
    local good, err = pcall(after_running)
    if not good then check(false, "after running: " .. tostring(err)) end
    good, err = pcall(platform_running)
    if not good then check(false, "platform running: " .. tostring(err)) end
    good, err = pcall(drills_turn_on)
    if not good then check(false, "drills turn on: " .. tostring(err)) end
  elseif e.tick == 1 + RUN_TICKS + DECON_TICKS / 2 and state then
    local good, err = pcall(platform_make_room)
    if not good then check(false, "platform room: " .. tostring(err)) end
  elseif e.tick == 1 + RUN_TICKS + DECON_TICKS and state then
    local good, err = pcall(drills_after)
    if not good then check(false, "drills after: " .. tostring(err)) end
    good, err = pcall(surfaces_after)
    if not good then check(false, "surfaces after: " .. tostring(err)) end
    good, err = pcall(after_deconstruction)
    if not good then check(false, "after deconstruction: " .. tostring(err)) end
    good, err = pcall(platform_after)
    if not good then check(false, "platform after: " .. tostring(err)) end
    good, err = pcall(tidy_turn_off)
    if not good then check(false, "tidy turn off: " .. tostring(err)) end
  elseif e.tick == 1 + RUN_TICKS + DECON_TICKS + OFF_TICKS and state then
    local good, err = pcall(tidy_off_after)
    if not good then check(false, "tidy off: " .. tostring(err)) end
    good, err = pcall(rerouted_after)
    if not good then check(false, "rerouted: " .. tostring(err)) end
    good, err = pcall(platform_off_after)
    if not good then check(false, "platform off: " .. tostring(err)) end
    say(ok and "RESULT PASS" or "RESULT FAIL")
  end
end)
