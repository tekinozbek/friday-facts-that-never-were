-- Keep Ingredients (part of Friday Facts That Never Were)
--
-- When a circuit signal changes a machine's recipe, the game ejects everything in the machine. The new
-- recipe only starts once inserters have taken all of it out, even what the new recipe needs too. This
-- puts those shared ingredients back into the machine. Off by default (map setting).
--
-- The game only says what the new recipe is once nothing ejected is left, and the ejected items can be
-- taken but not put back. So this holds the old recipe's ingredients until the new recipe is set, and
-- then puts the shared ones in. To eject the others again, it sets the old recipe for one tick, and the
-- game ejects them itself. The machine waits for those as it always does.

local SETTING = "friday-facts-keep-ingredients"
-- No event tells when a machine is set to take its recipe from circuits. So all machines are checked
-- for that, one part each tick, and each one has its turn once in this many ticks.
local SCAN_TICKS = 300
-- How long an empty machine may go without a recipe. The game sets the next one after a tick, so after
-- this there is no signal for one, and the held items are ejected.
local MAX_IDLE_TICKS = 3
-- A machine with one of these statuses has a recipe, so nothing is ejected.
local HAS_RECIPE = {
  [defines.entity_status.working] = true, [defines.entity_status.full_output] = true,
  [defines.entity_status.item_ingredient_shortage] = true, [defines.entity_status.fluid_ingredient_shortage] = true,
}
-- An empty machine changes its recipe without ejecting anything. So the recipe is read again this often,
-- and when the status changes. Reading only the status is much faster.
local RECIPE_TICKS = 10
local DUMP = defines.inventory.assembling_machine_dump
local INPUT = defines.inventory.crafter_input

-- storage.assemblers: unit numbers of all assembling machines, as a list. Only kept up to date while the
--   setting is on. These are not the machines themselves, since a long list of those slows down Lua.
-- storage.assembler_cursor: the last one that was checked.
-- storage.recipe_machines: by unit number, the machines that take their recipe from circuits. This is
--   checked again in each machine's turn. Each has:
--   entity
--   surface, position: where it is, while something is held
--   recipe, quality: names of its last recipe. While something is held, the one that it came from.
--   status: its status when it was last checked
--   held: script inventory with the items being held, or nil
--   ejected: whether what is ejected now has been dealt with and is for the inserters
--   idle: for how many ticks it has been empty without a recipe while something is held
--   was_disabled: set for the one tick that the machine is stopped, to what disabled_by_script was

local function enabled()
  return settings.global[SETTING].value
end

local function uses_circuit_recipe(entity)
  local behavior = entity.get_control_behavior()
  return behavior ~= nil and behavior.circuit_set_recipe
end

local function watch(entity)
  local machines = storage.recipe_machines
  local unit = entity.unit_number
  machines[unit] = machines[unit] or { entity = entity }
  local machine = machines[unit]
  local recipe, quality = entity.get_recipe()
  if recipe and not machine.held then machine.recipe, machine.quality = recipe.name, quality.name end
  return machine
end

local function add_assembler(entity)
  storage.assemblers[#storage.assemblers + 1] = entity.unit_number
  if uses_circuit_recipe(entity) then watch(entity) end
end

local unwatch -- defined below

local function find_all()
  storage.recipe_machines = storage.recipe_machines or {}
  storage.assemblers, storage.assembler_cursor = {}, 0
  if not enabled() then return end
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered({ type = "assembling-machine" })) do add_assembler(entity) end
  end
end

local function scan()
  local list = storage.assemblers
  for _ = 1, math.ceil(#list / SCAN_TICKS) do
    local i = storage.assembler_cursor + 1
    if i > #list then i = 1 end
    if not list[i] then return end
    local entity = game.get_entity_by_unit_number(list[i])
    if entity then
      storage.assembler_cursor = i
      if uses_circuit_recipe(entity) then
        watch(entity)
      else
        unwatch(entity.unit_number)
      end
    else
      list[i] = list[#list]
      list[#list] = nil
    end
  end
end

-- The names of a recipe's solid ingredients, as a set.
local ingredients = {}
local function get_ingredients(recipe)
  if not ingredients[recipe] then
    local names, prototype = {}, prototypes.recipe[recipe]
    for _, ingredient in pairs(prototype and prototype.ingredients or {}) do
      if ingredient.type == "item" then names[ingredient.name] = true end
    end
    ingredients[recipe] = names
  end
  return ingredients[recipe]
end

local function is_ingredient(stack, recipe, quality)
  return stack.quality.name == quality and get_ingredients(recipe)[stack.name] == true
end

-- Moves items from an inventory to those held for the machine: all of them, or only the ingredients of
-- its last recipe.
local function hold(machine, inventory, only_ingredients)
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read and (not only_ingredients or is_ingredient(stack, machine.recipe, machine.quality)) then
      if not machine.held then
        machine.held = game.create_inventory(0)
        machine.surface, machine.position = machine.entity.surface, machine.entity.position
      end
      local held = machine.held
      -- A machine can hold more than a full stack in one slot.
      while stack.valid_for_read do
        held.resize(#held + 1)
        held[#held].transfer_stack(stack)
      end
    end
  end
end

-- Puts held items into the machine, as many as fit. filter (optional) says which.
local function put_in(machine, filter)
  local input, held = machine.entity.get_inventory(INPUT), machine.held
  for i = 1, #held do
    local stack = held[i]
    if stack.valid_for_read and (not filter or filter(stack)) then
      local left = stack.count - input.insert(stack)
      if left > 0 then stack.count = left else stack.clear() end
    end
  end
end

local function forget_if_empty(machine)
  if machine.held and machine.held.is_empty() then
    machine.held.destroy()
    machine.held, machine.surface, machine.position = nil, nil, nil
  end
end

local function spill(machine, filter)
  for i = 1, #machine.held do
    local stack = machine.held[i]
    if stack.valid_for_read and (not filter or filter(stack)) then
      machine.surface.spill_item_stack({ position = machine.position, stack = stack, allow_belts = false })
      stack.clear()
    end
  end
  forget_if_empty(machine)
end

-- Has the game eject held items again. filter (optional) says which. The machine must be empty, except
-- for what inserters just put in for a new recipe. That is held too.
local function eject(machine, filter)
  local entity = machine.entity
  if not (prototypes.recipe[machine.recipe] and prototypes.quality[machine.quality]) then
    return spill(machine, filter) -- another mod that added the old recipe is gone
  end
  local behavior = entity.get_control_behavior()
  hold(machine, entity.get_inventory(INPUT))
  behavior.circuit_set_recipe = false
  -- This gives back what a craft that just started has used.
  for _, item in pairs(entity.set_recipe(machine.recipe, machine.quality)) do
    machine.held.resize(#machine.held + math.ceil(item.count / prototypes.item[item.name].stack_size))
    machine.held.insert(item)
  end
  put_in(machine, filter)
  -- What the old recipe doesn't take, such as an ingredient that spoiled.
  spill(machine, filter)
  -- With all its ingredients back, the machine would start the old recipe again before the game ejects them.
  machine.was_disabled = entity.disabled_by_script
  entity.disabled_by_script = true
  behavior.circuit_set_recipe = true
  machine.ejected = true
end

-- Something is held and the machine has a recipe again.
local function return_held(machine, recipe, quality)
  local function is_left_over(stack) return not is_ingredient(stack, recipe, quality) end
  local left_over = false
  for i = 1, #machine.held do
    local stack = machine.held[i]
    left_over = left_over or (stack.valid_for_read and is_left_over(stack))
  end
  if left_over then
    eject(machine, is_left_over)
  else
    put_in(machine)
    forget_if_empty(machine) -- if something doesn't fit, it goes in later
  end
end

-- Someone turned off the circuit option of a machine, so the game won't eject anything any more.
function unwatch(unit)
  local machine = storage.recipe_machines[unit]
  if not machine then return end
  storage.recipe_machines[unit] = nil
  if machine.was_disabled ~= nil then machine.entity.disabled_by_script = machine.was_disabled end
  if not machine.held then return end
  if machine.entity.get_recipe() then put_in(machine) end
  spill(machine)
end

local function update(machine)
  local entity = machine.entity
  if machine.was_disabled ~= nil then
    entity.disabled_by_script = machine.was_disabled
    machine.was_disabled = nil
  end

  local recipe, quality = entity.get_recipe()
  if recipe then
    machine.ejected, machine.idle = nil, nil
    if machine.held then return_held(machine, recipe.name, quality.name) end
    if not machine.held or not machine.ejected then machine.recipe, machine.quality = recipe.name, quality.name end
    return
  end
  if not machine.recipe then return end

  local dump = entity.get_inventory(DUMP)
  if not dump.is_empty() then
    machine.idle = nil
    if not machine.ejected and enabled() then hold(machine, dump, true) end
    machine.ejected = true
  elseif machine.held then
    machine.idle = (machine.idle or 0) + 1
    if machine.idle > MAX_IDLE_TICKS then
      machine.idle = nil
      eject(machine)
    end
  end
end

-- The machine is gone. If it was upgraded, there is a new one in its place that gets the held items.
local function replace(machine)
  if not machine.held then return end
  local entity = machine.surface.valid and machine.surface.find_entities_filtered({
    type = "assembling-machine", position = machine.position, limit = 1,
  })[1]
  if entity then
    local new = watch(entity)
    if not new.held then
      new.held, new.recipe, new.quality = machine.held, machine.recipe, machine.quality
      new.surface, new.position, new.ejected = machine.surface, machine.position, machine.ejected
      return
    end
  end
  machine.held.destroy() -- destroyed, like everything else in it
end

script.on_event(defines.events.on_tick, function(event)
  local machines = storage.recipe_machines
  if not machines then return end
  local on = enabled()
  if on then scan() elseif not next(machines) then return end

  local gone
  for unit, machine in pairs(machines) do
    if not machine.entity.valid then
      gone = gone or {}
      gone[#gone + 1] = unit
    elseif machine.held or machine.was_disabled ~= nil then
      if uses_circuit_recipe(machine.entity) then update(machine) else unwatch(unit) end
    else
      local status = machine.entity.status
      if status ~= machine.status or not HAS_RECIPE[status] or (event.tick + unit) % RECIPE_TICKS == 0 then
        machine.status = status
        update(machine)
      end
    end
    -- With the setting off, only what is still held matters.
    if not on and machine.entity.valid and not machine.held and machine.was_disabled == nil then machines[unit] = nil end
  end
  for _, unit in ipairs(gone or {}) do
    local machine = machines[unit]
    machines[unit] = nil
    replace(machine)
  end
end)

local assemblers_only = { { filter = "type", type = "assembling-machine" } }
for _, name in ipairs({
  "on_built_entity", "on_robot_built_entity", "on_space_platform_built_entity", "script_raised_built",
  "script_raised_revive", "on_entity_cloned",
}) do
  script.on_event(defines.events[name], function(event)
    local entity = event.entity or event.destination
    -- A copy of a machine in the one tick that it is stopped would stay stopped.
    local source = event.source and event.source.valid and (storage.recipe_machines or {})[event.source.unit_number]
    if source and source.was_disabled ~= nil and entity.valid then entity.disabled_by_script = source.was_disabled end
    if storage.assemblers and enabled() and entity.valid then add_assembler(entity) end
  end, assemblers_only)
end

-- control.lua calls these, since a mod can only have one handler for each.
return {
  find_all = find_all,
  on_setting_changed = function(event)
    if event.setting == SETTING then find_all() end
  end,
  -- Whoever mines the machine gets the held items too.
  on_mined = function(event)
    local unit = event.entity.unit_number
    local machine = storage.recipe_machines and storage.recipe_machines[unit]
    if not (machine and machine.held) then return end
    for i = 1, #machine.held do
      local stack = machine.held[i]
      if stack.valid_for_read then event.buffer.insert(stack) end
    end
    machine.held.destroy()
    machine.held = nil
  end,
}
