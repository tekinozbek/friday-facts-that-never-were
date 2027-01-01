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
--
-- Without a signal for a new recipe, everything is ejected. When a signal comes, this takes the old
-- recipe's ingredients that are still there back out, and holds them again. If it never saw the old recipe,
-- because the machine ejected everything before the mod knew it, it takes what the signal's recipe needs.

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
-- While something is ejected, a machine's signals are read this often. That is slow if there are many
-- signals, so with many such machines, it is less often: for about this many machines each tick.
local SIGNAL_TICKS, SIGNAL_MACHINES = 10, 10
-- How often in a row the same signals are tried again because they were gone for a moment. A machine that
-- reads its own contents changes its signals itself, so without a limit this could go on forever.
local MAX_RETRIES = 3
local DUMP = defines.inventory.assembling_machine_dump
local INPUT = defines.inventory.crafter_input

-- storage.assemblers: unit numbers of all assembling machines, as a list. Only kept up to date while the
--   setting is on. These are not the machines themselves, since a long list of those slows down Lua.
-- storage.assembler_cursor: the last one that was checked.
-- storage.waiting_machines: how many machines had something ejected in them in the last tick.
-- storage.recipe_machines: by unit number, the machines that take their recipe from circuits. This is
--   checked again in each machine's turn. Each has:
--   entity
--   surface, position: where it is, while something is held
--   recipe, quality: names of its last recipe. While something is held, the one that it came from.
--   status: its status when it was last checked
--   held: script inventory with the items being held, or nil
--   guessed: set if the recipe above comes from a signal, since the mod never saw the machine's last one
--   ejected: whether what is ejected now has been dealt with and is for the inserters
--   signals: the signals when something ejected was last there, from read_signals. nil to try them again.
--   retries: how many times in a row they were tried again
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

-- The signals that can set a machine's recipe, as a string to compare. Without the amounts, since those
-- can change all the time.
local function read_signals(entity)
  local connectors, names = defines.wire_connector_id, {}
  for _, signal in pairs(entity.get_signals(connectors.circuit_red, connectors.circuit_green) or {}) do
    local id = signal.signal
    if id.type ~= "virtual" then
      local quality = id.quality and (id.quality.name or id.quality) or "normal"
      names[#names + 1] = (id.type or "item") .. "/" .. id.name .. "/" .. quality .. (signal.count > 0 and "+" or "-")
    end
  end
  table.sort(names)
  return table.concat(names, " ")
end

-- Whether there are signals, and not the same ones as last time. Each set of signals is only tried once.
-- If the machine can't use them, the items would be held and ejected again and again.
local function has_new_signals(machine)
  local signals = read_signals(machine.entity)
  local new = signals ~= "" and signals ~= machine.signals
  machine.signals = signals
  if signals == "" then machine.retries = nil end
  return new
end

-- Whether the machine can make this recipe now.
local function can_make(entity, name)
  local recipe = entity.force.recipes[name]
  if not (recipe and recipe.enabled) then return false end
  local categories = entity.prototype.crafting_categories
  for _, category in pairs(recipe.categories) do
    if categories[category] then return true end
  end
  return false
end

-- The recipe and quality that the signals probably set. As in the game, a recipe signal goes before others.
local function recipe_from_signals(entity)
  local connectors, recipe, quality = defines.wire_connector_id, nil, nil
  for _, signal in pairs(entity.get_signals(connectors.circuit_red, connectors.circuit_green) or {}) do
    local id = signal.signal
    if signal.count > 0 and id.type ~= "virtual" and (not recipe or id.type == "recipe") then
      local found = can_make(entity, id.name) and id.name
      if not found and not id.type then -- an item whose recipe has another name
        local filter = { filter = "has-product-item", elem_filters = { { filter = "name", name = id.name } } }
        for name in pairs(prototypes.get_recipe_filtered({ filter })) do
          if can_make(entity, name) then found = name break end
        end
      end
      if found then
        recipe, quality = found, id.quality and (id.quality.name or id.quality) or "normal"
        if id.type == "recipe" then break end
      end
    end
  end
  return recipe, quality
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

-- Puts held items into the machine, as many as fit. filter (optional) says which. Returns whether any did.
local function put_in(machine, filter)
  local input, held, inserted = machine.entity.get_inventory(INPUT), machine.held, false
  for i = 1, #held do
    local stack = held[i]
    if stack.valid_for_read and (not filter or filter(stack)) then
      local count = input.insert(stack)
      local left = stack.count - count
      inserted = inserted or count > 0
      if left > 0 then stack.count = left else stack.clear() end
    end
  end
  return inserted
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
  local inserted = put_in(machine, filter)
  -- What the old recipe doesn't take, such as an ingredient that spoiled. If there are only too many of an
  -- ingredient, the rest stays held, and is ejected when these are gone.
  spill(machine, function(stack)
    return (not filter or filter(stack)) and not (inserted and is_ingredient(stack, machine.recipe, machine.quality))
  end)
  -- With all its ingredients back, the machine would start the old recipe again before the game ejects them.
  machine.was_disabled = entity.disabled_by_script
  entity.disabled_by_script = true
  behavior.circuit_set_recipe = true
  machine.ejected = true
end

-- Something is held and the machine has a recipe again. on: whether the setting is on.
local function return_held(machine, recipe, quality, on)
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
    -- With the setting off, the mod may be removed soon, and what it still holds would be lost.
    if not on and machine.held then spill(machine) end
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

-- on: whether the setting is on. read_now: whether it is this machine's turn to have its signals read.
-- Returns whether something ejected is in the machine.
local function update(machine, on, read_now)
  local entity = machine.entity
  if machine.was_disabled ~= nil then
    entity.disabled_by_script = machine.was_disabled
    machine.was_disabled = nil
  end

  local recipe, quality = entity.get_recipe()
  if recipe then
    machine.ejected, machine.idle, machine.guessed, machine.retries = nil, nil, nil, nil
    if machine.held then return_held(machine, recipe.name, quality.name, on) end
    -- If the old recipe's ingredients were just ejected again, it is still the one that they came from.
    if not machine.ejected then machine.recipe, machine.quality = recipe.name, quality.name end
    return
  end
  local dump = entity.get_inventory(DUMP)
  if not dump.is_empty() then
    machine.idle = nil
    if on and (read_now or not machine.ejected) then
      local new_signals = has_new_signals(machine)
      if new_signals and not machine.held and (machine.guessed or not machine.recipe) then
        machine.recipe, machine.quality = recipe_from_signals(entity)
        machine.guessed = true
      end
      if machine.recipe and (new_signals or not machine.ejected) then hold(machine, dump, true) end
    end
    machine.ejected = true
    return true
  elseif machine.held then
    -- The signals were gone for a moment, or are new. If they don't set a recipe in time, try them again.
    if machine.signals and (machine.retries or 0) < MAX_RETRIES and read_signals(entity) ~= machine.signals then
      machine.signals = nil
      machine.retries = (machine.retries or 0) + 1
    end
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
      new.guessed = machine.guessed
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

  local signal_ticks, waiting = SIGNAL_TICKS, 0
  -- Doubled, so that a machine's turn still comes when the number of machines changes all the time.
  while (storage.waiting_machines or 0) > signal_ticks * SIGNAL_MACHINES do signal_ticks = signal_ticks * 2 end

  local gone
  for unit, machine in pairs(machines) do
    local read_now = (event.tick + unit) % signal_ticks == 0
    if not machine.entity.valid then
      gone = gone or {}
      gone[#gone + 1] = unit
    elseif machine.held or machine.was_disabled ~= nil then
      if not uses_circuit_recipe(machine.entity) then
        unwatch(unit)
      elseif update(machine, on, read_now) then
        waiting = waiting + 1
      end
    else
      local status = machine.entity.status
      if status ~= machine.status or not HAS_RECIPE[status] or (event.tick + unit) % RECIPE_TICKS == 0 then
        machine.status = status
        if update(machine, on, read_now) then waiting = waiting + 1 end
      end
    end
    -- With the setting off, only what is still held matters.
    if not on and machine.entity.valid and not machine.held and machine.was_disabled == nil then machines[unit] = nil end
  end
  storage.waiting_machines = waiting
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
