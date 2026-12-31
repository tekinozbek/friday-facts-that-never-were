-- Checks Keep Ingredients: machines whose recipe a constant combinator sets, on their own surface. Each
-- case is a list of steps with the tick they run at, counted from the start of the case.

local FORCE = "friday-facts-keep-ingredients" -- its own, so research doesn't change the other tests
local SETTING = "friday-facts-keep-ingredients"
local check, s, cases
local DUMP, INPUT = defines.inventory.assembling_machine_dump, defines.inventory.crafter_input
local RED = defines.wire_connector_id.circuit_red

local function set(value) remote.call("friday-facts-test-hook", "set", SETTING, value) end

local function signal(c, recipe, quality)
  local section = c.combinator.get_control_behavior().get_section(1)
  if recipe then
    section.set_slot(1, { value = { type = "recipe", name = recipe, quality = quality or "normal" }, min = 1 })
  else
    section.clear_slot(1)
  end
end

local function recipe(c)
  local r, q = c.machine.get_recipe()
  return r and (r.name .. (q.name ~= "normal" and "/" .. q.name or "")) or "none"
end
local function list(inventory)
  local names = {}
  for _, item in pairs(inventory and inventory.get_contents() or {}) do names[#names + 1] = item.name .. "=" .. item.count end
  table.sort(names)
  return table.concat(names, " ")
end
local function input(c) return list(c.machine.get_inventory(INPUT)) end
local function dump(c) return list(c.machine.get_inventory(DUMP)) end
local function chest(c) return list(c.chest.get_inventory(defines.inventory.chest)) end
local function on_ground(c)
  local n = 0
  for _, e in pairs(s.find_entities_filtered({ name = "item-on-ground", position = c.machine_position, radius = 8 })) do
    n = n + e.stack.count
  end
  return n
end

local function eq(got, want, what)
  check(got == want, "keep ingredients: " .. what .. " (" .. tostring(got) .. (got == want and "" or ", want " .. tostring(want)) .. ")")
end

-- A machine at (x, 0) with a combinator, and a chest that bulk inserters fill from the machine.
local function build(x, inserters)
  local function make(name, dx, dy, extra)
    local spec = { name = name, position = { x + dx, dy }, force = FORCE }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return assert(s.create_entity(spec), "could not place " .. name)
  end
  make("substation", 5, 5)
  local c = { machine = make("assembling-machine-3", 0.5, 0.5, { raise_built = true }), combinator = make("constant-combinator", 3.5, 0.5) }
  c.machine_position = c.machine.position
  c.machine.get_wire_connector(RED, true).connect_to(c.combinator.get_wire_connector(RED, true))
  c.machine.get_or_create_control_behavior().circuit_set_recipe = true
  c.chest = make("steel-chest", 0.5, -2.5)
  for i = 1, inserters or 0 do
    c.inserter = make("bulk-inserter", ({ 0.5, -0.5, 1.5 })[i], -1.5, { direction = defines.direction.south })
    if i > 1 then make("steel-chest", ({ 0.5, -0.5, 1.5 })[i], -2.5) end
  end
  return c
end

local function put(c, items)
  for name, count in pairs(items) do c.machine.insert({ name = name, count = count }) end
end

-- Copies the machine to a free spot, like a mod that moves an area.
local function copy(c)
  local n = #c.copies
  if c.machine.disabled_by_script then c.stopped = c.stopped + 1 end
  local position = { c.machine_position.x + (n % 3 - 1) * 4, 8.5 + math.floor(n / 3) * 4 }
  c.copies[n + 1] = assert(c.machine.clone({ position = position }), "could not copy the machine")
end

-- 310 ticks is enough for the scan to find each machine.
local START = 310
local definitions = {
  -- The case that this feature is for. 4 circuits are too few to start a module, so it is idle.
  { "modules", 3, {
    [0] = function(c) signal(c, "speed-module") end,
    [5] = function(c) put(c, { ["electronic-circuit"] = 4, ["advanced-circuit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module") end,
    [START + 10] = function(c)
      eq(recipe(c), "productivity-module", "the next module starts right away")
      eq(input(c), "advanced-circuit=4 electronic-circuit=4", "both circuits stay in the machine")
      signal(c, "efficiency-module")
    end,
    [START + 20] = function(c)
      eq(recipe(c), "efficiency-module", "it works a second time")
      eq(input(c), "advanced-circuit=4 electronic-circuit=4", "both circuits stay again")
      eq(chest(c), "", "inserters took no circuits")
    end,
  } },
  -- The machine finishes what it makes first. The product goes out and the rest stays.
  { "working", 1, {
    [0] = function(c) signal(c, "iron-gear-wheel") end,
    [START] = function(c)
      c.plates = c.machine.insert({ name = "iron-plate", count = 150 })
      signal(c, "iron-stick")
    end,
    [START + 90] = function(c)
      eq(recipe(c), "iron-stick", "a working machine changes its recipe")
      -- 2 plates for a gear and 1 for 2 sticks. The one it is making now is already paid for.
      local gears = c.chest.get_item_count("iron-gear-wheel")
      local sticks = c.machine.get_item_count("iron-stick") + c.chest.get_item_count("iron-stick")
        + (c.inserter.held_stack.valid_for_read and c.inserter.held_stack.count or 0)
      eq(gears, 1, "the finished gear goes out")
      eq(c.plates - 2 * gears - sticks / 2 - 1, c.machine.get_item_count("iron-plate"), "more than a full stack of plates stays, and none are lost")
      eq(c.chest.get_item_count("iron-plate") + on_ground(c), 0, "inserters took no plates")
    end,
  } },
  -- What the new recipe doesn't use is ejected, and the rest waits until it is gone.
  { "left over", 0, {
    [0] = function(c) signal(c, "speed-module-2") end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4, ["processing-unit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module-2") end,
    [START + 10] = function(c)
      eq(dump(c), "speed-module=3", "only the old module is ejected")
      eq(recipe(c), "none", "the machine waits until it is taken")
      eq(c.machine.disabled_by_script, false, "the machine isn't left stopped")
      c.machine.get_inventory(DUMP).clear()
    end,
    [START + 15] = function(c)
      eq(recipe(c), "productivity-module-2", "then the new recipe starts")
      eq(input(c), "advanced-circuit=4 processing-unit=4", "the shared ingredients are back")
    end,
  } },
  -- The signal changes again while the machine waits.
  { "changed twice", 0, {
    [0] = function(c) signal(c, "speed-module-2") end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4, ["processing-unit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module-2") end,
    [START + 10] = function(c) signal(c, "speed-module") c.machine.get_inventory(DUMP).clear() end,
    [START + 20] = function(c)
      eq(dump(c), "processing-unit=4", "an ingredient that a third recipe doesn't use is ejected too")
      c.machine.get_inventory(DUMP).clear()
    end,
    [START + 25] = function(c) eq(recipe(c) .. " " .. input(c), "speed-module advanced-circuit=4", "the third recipe keeps what it shares") end,
  } },
  -- Nothing in common, with enough for the old recipe to start again.
  { "full set", 0, {
    [0] = function(c) signal(c, "iron-gear-wheel") end,
    [START] = function(c)
      c.machine.disabled_by_script = true -- so that the old recipe doesn't use them
      put(c, { ["iron-plate"] = 20 })
      signal(c, "copper-cable")
    end,
    [START + 10] = function(c)
      eq(dump(c), "iron-plate=20", "enough for the old recipe doesn't start it again")
      eq(c.machine.disabled_by_script, true, "a machine that another mod stopped stays stopped")
      eq(c.machine.products_finished, 0, "nothing was made")
    end,
  } },
  { "full set, running", 1, {
    [0] = function(c) signal(c, "iron-gear-wheel") end,
    [START] = function(c) put(c, { ["iron-plate"] = 22 }) end,
    [START + 5] = function(c) signal(c, "copper-cable") end,
    [START + 200] = function(c)
      eq(recipe(c), "copper-cable", "the recipe changes when inserters took everything")
      eq(c.chest.get_item_count("iron-plate") + 2 * c.chest.get_item_count("iron-gear-wheel"), 22, "all plates came out, as plates or gears")
    end,
  } },
  { "no signal", 0, {
    [0] = function(c) signal(c, "speed-module") end,
    [5] = function(c) put(c, { ["electronic-circuit"] = 4 }) end,
    [START] = function(c) signal(c) end,
    [START + 15] = function(c)
      eq(dump(c), "electronic-circuit=4", "without a signal, the circuits are ejected")
    end,
  } },
  -- The game only sets the next recipe once the products are gone, so until then the mod can't know that
  -- there is none.
  { "no signal, products", 0, {
    [0] = function(c) signal(c, "iron-gear-wheel") end,
    [5] = function(c) c.plates = c.machine.insert({ name = "iron-plate", count = 21 }) end,
    [START] = function(c) signal(c) end,
    [START + 200] = function(c)
      eq(c.plates .. ": " .. dump(c), "21: iron-gear-wheel=10", "without a signal, the plate that is left waits for the products")
      c.machine.get_inventory(DUMP).clear()
    end,
    [START + 215] = function(c) eq(dump(c), "iron-plate=1", "and is ejected when they are gone") end,
  } },
  { "quality", 0, {
    [0] = function(c) signal(c, "speed-module") end,
    [5] = function(c) put(c, { ["electronic-circuit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module", "uncommon") end,
    [START + 10] = function(c)
      eq(dump(c), "electronic-circuit=4", "circuits of another quality are ejected")
      c.machine.get_inventory(DUMP).clear()
    end,
    [START + 15] = function(c) eq(recipe(c), "productivity-module/uncommon", "then the uncommon recipe starts") end,
  } },
  { "fluid", 0, {
    [0] = function(c) signal(c, "processing-unit") end,
    [5] = function(c)
      put(c, { ["electronic-circuit"] = 10, ["advanced-circuit"] = 1 })
      c.machine.insert_fluid({ name = "sulfuric-acid", amount = 10 })
    end,
    [START] = function(c) signal(c, "speed-module") end,
    [START + 10] = function(c)
      eq(recipe(c) .. " " .. input(c), "speed-module advanced-circuit=1 electronic-circuit=10", "a recipe with a fluid keeps its circuits too")
    end,
  } },
  -- The mod stops the machine for one of these ticks.
  { "copied", 0, {
    [0] = function(c) signal(c, "speed-module-2") end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module-2") c.copies = {} c.stopped = 0 end,
    [START + 1] = copy, [START + 2] = copy, [START + 3] = copy, [START + 4] = copy, [START + 5] = copy, [START + 6] = copy,
    [START + 15] = function(c)
      local stopped = 0
      for _, machine in ipairs(c.copies) do if machine.disabled_by_script then stopped = stopped + 1 end end
      eq(#c.copies .. "," .. c.stopped, "6,1", "copies of a machine, one of them while it is stopped")
      eq(stopped, 0, "no copy stays stopped")
    end,
  } },
  { "upgrade", 0, {
    [0] = function(c) signal(c, "speed-module-2") end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module-2") end,
    [START + 10] = function(c)
      c.machine = s.create_entity({ name = "assembling-machine-2", position = c.machine_position, force = FORCE, fast_replace = true, spill = false, raise_built = true })
      c.machine.get_inventory(DUMP).clear()
    end,
    [START + 25] = function(c)
      eq(recipe(c) .. " " .. input(c), "productivity-module-2 advanced-circuit=4", "a machine that is replaced keeps them")
    end,
  } },
  { "robot", 0, {
    [0] = function(c)
      signal(c, "speed-module-2")
      local port = s.create_entity({ name = "roboport", position = { c.machine_position.x, 10 }, force = FORCE })
      port.get_inventory(defines.inventory.roboport_robot).insert({ name = "construction-robot", count = 5 })
      c.storage = s.create_entity({ name = "storage-chest", position = { c.machine_position.x, 7.5 }, force = FORCE })
    end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module-2") end,
    [START + 10] = function(c) c.machine.order_deconstruction(FORCE) end,
    [START + 900] = function(c)
      eq(list(c.storage.get_inventory(defines.inventory.chest)), "advanced-circuit=4 assembling-machine-3=1 speed-module=3",
        "a robot that removes the machine gets everything")
    end,
  } },
  { "switched off", 0, {
    [0] = function(c) signal(c, "speed-module-2") end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4 }) end,
    [START] = function(c) signal(c, "productivity-module-2") end,
    [START + 10] = function(c) c.machine.get_control_behavior().circuit_set_recipe = false end,
    [START + 15] = function(c)
      eq(on_ground(c), 4, "without the circuit option, the held items fall on the ground")
    end,
  } },
  -- The setting is turned off at 1500. The held item still goes back, and later changes work as in the game.
  { "setting off", 0, {
    [0] = function(c) signal(c, "speed-module-2") end,
    [5] = function(c) put(c, { ["speed-module"] = 3, ["advanced-circuit"] = 4 }) end,
    [1490] = function(c) signal(c, "productivity-module-2") end,
    [1500] = function(c) set(false) end,
    [1510] = function(c) c.machine.get_inventory(DUMP).clear() end,
    [1520] = function(c)
      eq(recipe(c) .. " " .. input(c), "productivity-module-2 advanced-circuit=4", "items held when the setting is turned off go back")
      signal(c, "speed-module-2")
    end,
    [1530] = function(c) eq(recipe(c) .. " " .. dump(c), "none advanced-circuit=4", "with the setting off, everything is ejected") end,
  } },
}

return {
  setup = function(check_function)
    check = check_function
    eq(settings.global[SETTING].value, false, "off by default")
    set(true)
    s = game.create_surface("friday-facts-keep-ingredients", { width = 600, height = 64 })
    s.request_to_generate_chunks({ 0, 0 }, 10)
    s.force_generate_chunk_requests()
    local tiles = {}
    for x = -20, 300 do for y = -10, 15 do tiles[#tiles + 1] = { name = "grass-1", position = { x, y } } end end
    s.set_tiles(tiles)
    for _, e in pairs(s.find_entities_filtered({ area = { { -20, -10 }, { 300, 15 } } })) do e.destroy() end
    game.create_force(FORCE).research_all_technologies()
    local power = s.create_entity({ name = "electric-energy-interface", position = { -2, 7 }, force = FORCE })
    power.power_production = 1e8
    power.electric_buffer_size = 1e10
    power.energy = 1e10
    cases = {}
    for i, definition in ipairs(definitions) do
      local case = build((i - 1) * 16, definition[2])
      case.name, case.steps = definition[1], definition[3]
      cases[i] = case
    end
  end,
  on_tick = function(tick)
    for _, case in ipairs(cases or {}) do
      local step = case.steps[tick]
      if step then
        local good, err = pcall(step, case)
        if not good then check(false, "keep ingredients, " .. case.name .. ": " .. tostring(err)) end
      end
    end
  end,
}
