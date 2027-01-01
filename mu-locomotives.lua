-- MU Locomotives (part of Friday Facts That Never Were)
--
-- In the game, only locomotives that face the way the train moves push it. The ones that face the other
-- way do nothing and use no fuel. With this, they help too, and use their own fuel for it. Off by
-- default (map setting).
--
-- A mod can't change the power of a locomotive, only what it burns. So data-final-fixes.lua makes hidden
-- copies of every fuel, each with a different amount of extra acceleration. A locomotive that pushes burns
-- the copy that adds the power of those facing the other way, and this takes the fuel for it from them.
-- The game also takes the top speed only from the locomotives that push, and lowers it if more of them
-- face the other way: with 1 against 2, it is half. So there are copies of each of these with other top
-- speeds too, and the train gets the average of all its locomotives, as if all of them faced forward.
-- Only a fuel that is already burning is replaced. The items in the locomotive are always normal fuel.

local SETTING = "friday-facts-mu-locomotives"
local PREFIX = "friday-facts-mu-"
-- The longest time between two looks at a moving train, if no player looks at its locomotives.
local MAX_WAIT = 60
-- The next fuel starts this many ticks before the last one is used up. The game would start it as normal
-- fuel, and brake the train at once if that has a lower top speed. Each train adds up to EARLY_SPREAD to
-- this, so that trains that left together don't all do it in the same tick.
local EARLY_TICKS, EARLY_SPREAD = 6, 16
-- The shortest time between two looks while there is enough fuel. Less than EARLY_TICKS, so none is late.
local MIN_WAIT = 4
-- How often to look at a stopped train that a player can drive away: with someone in it, and without.
local DRIVER_WAIT, PARKED_WAIT = 5, 30
-- An automatic train in one of these states only moves again after its state changes.
local WAITS = {
  [defines.train_state.wait_station] = true, [defines.train_state.wait_signal] = true,
  [defines.train_state.no_path] = true, [defines.train_state.no_schedule] = true,
  [defines.train_state.destination_full] = true,
}
local MANUAL = { [defines.train_state.manual_control] = true, [defines.train_state.manual_control_stop] = true }

-- storage.mu_trains: by train id, the trains with locomotives in both directions. Nil while the setting
--   is off. Each has:
--   train
--   tick: when to look at it next, or nil while it waits
--   last: when it was last looked at
--   burning: by unit number, what each locomotive burned then: name and left (energy)
--   helped: by unit number, the locomotives that had fuel then, so they gave power if they faced back
--   front, back: how much of the other side's power the locomotives that face this way got then, 0 to 1
--   front_burners, back_burners: the locomotives that burn fuel then, by the way they face
-- storage.mu_spare: by unit number, energy that was left when the next fuel started. The game has no room
--   for it in a new piece, so it is added when some of that is used. Also kept while the setting is off.
--   Each has:
--   locomotive, energy
--   loose: true if its train isn't in mu_trains, so that nothing else adds it
-- storage.mu_queue: by tick, a list of ids of the trains to look at then
-- storage.mu_new: new trains without locomotives in both directions, to look at in the next tick

-- The hidden copies of each fuel, as a list for each step, and the fuel of each copy.
local STEPS = {} -- rising
local copies, originals = {}, {}
for fuel in pairs(prototypes.item) do
  if prototypes.item[PREFIX .. "1-" .. fuel] then copies[fuel] = {} end
end
for i, kind in ipairs(prototypes.mod_data[PREFIX .. "kinds"].data.kinds) do
  if kind.step ~= STEPS[#STEPS] then STEPS[#STEPS + 1] = kind.step end
  for fuel, lists in pairs(copies) do
    local name = PREFIX .. i .. "-" .. fuel
    local item = prototypes.item[name]
    lists[#STEPS] = lists[#STEPS] or {}
    table.insert(lists[#STEPS], {
      name = name, top = item.fuel_top_speed_multiplier, bonus = item.fuel_top_speed_multiplier_quality_bonus,
    })
    originals[name] = fuel
  end
end

-- With too many fuels, there are no copies. Then the other locomotives can't help, so they mustn't use
-- fuel either.
local function enabled()
  return next(copies) ~= nil and settings.global[SETTING].value
end

-- What a locomotive burns: the name of the normal fuel, its quality, and the energy left. Nil if nothing.
local function get_burning(burner)
  local burning = burner.currently_burning
  local left = burning and burner.remaining_burning_fuel or 0
  if left <= 0 then return end
  local name = burning.name.name
  return originals[name] or name, burning.quality, left, name
end

local function set_burning(burner, name, quality, left)
  burner.currently_burning = { name = name, quality = quality.name }
  burner.remaining_burning_fuel = left
end

-- Goes back to the normal fuel, also if it is used up but still there.
local function restore(locomotive)
  local burner = locomotive.burner
  local burning = burner and burner.currently_burning
  local fuel = burning and originals[burning.name.name]
  if fuel then set_burning(burner, fuel, burning.quality, burner.remaining_burning_fuel) end
end

-- Made when it is needed, since a save from an older build doesn't have it.
local function get_spares()
  storage.mu_spare = storage.mu_spare or {}
  return storage.mu_spare
end

local function get_spare(locomotive)
  local spare = get_spares()[locomotive.unit_number]
  return spare and spare.energy or 0
end

local function set_spare(locomotive, energy)
  get_spares()[locomotive.unit_number] = energy > 0 and { locomotive = locomotive, energy = energy } or nil
end

-- For a train that this no longer looks at.
local function restore_train(train)
  for _, side in pairs(train.locomotives) do
    for _, locomotive in pairs(side) do
      restore(locomotive)
      local spare = get_spares()[locomotive.unit_number]
      if spare then spare.loose = true end
    end
  end
end

-- The first fuel in the locomotive, which it burns next.
local function next_fuel(burner)
  local inventory = burner.inventory
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read and stack.prototype.fuel_value > 0 then return stack end
  end
end

-- Whether there is room for what is left of the fuel that was burned last. Without any slots for it, the
-- game throws it away.
local function has_room(burner)
  local burned, results = burner.currently_burning, burner.burnt_result_inventory
  local result = burned and burned.name.burnt_result
  if not result or not results or #results == 0 then return true end
  local item = { name = result.name, quality = burned.quality.name }
  return results.can_insert(item), item
end

-- Ends the fuel that was burned last and keeps what is left of it. Returns whether there was room for that.
local function finish(burner)
  local room, item = has_room(burner)
  if not room then return false end
  if item then burner.burnt_result_inventory.insert(item) end
  burner.currently_burning = nil
  return true
end

-- Starts to burn the next fuel, as the game does when a locomotive needs it. Returns its energy, or nil.
local function light(locomotive)
  local burner = locomotive.burner
  local stack = next_fuel(burner)
  if not stack or not finish(burner) then return end
  local name, quality, left = stack.name, stack.quality, stack.prototype.fuel_value
  stack.count = stack.count - 1
  local statistics = locomotive.force.get_item_production_statistics(locomotive.surface)
  statistics.on_flow({ name = name, quality = quality.name }, -1)
  set_burning(burner, name, quality, left)
  return left
end

-- Takes energy from the fuel of a locomotive.
local function use_fuel(locomotive, energy)
  local burner = locomotive.burner
  local spare = get_spare(locomotive)
  if spare > 0 then
    set_spare(locomotive, spare - energy)
    energy = math.max(0, energy - spare)
  end
  local _, _, left = get_burning(burner)
  left = left or 0
  while energy >= left do
    energy = energy - left
    left = light(locomotive)
    if not left then
      if burner.currently_burning then
        burner.remaining_burning_fuel = 0
        finish(burner) -- if there is no room, refill tries again
      end
      return
    end
  end
  burner.remaining_burning_fuel = left - energy
end

-- How much fuel energy a locomotive uses in a tick at full power.
local function get_use(locomotive)
  local prototype = locomotive.prototype
  return prototype.get_max_energy_usage(locomotive.quality) / prototype.burner_prototype.effectivity
end

-- How much fuel energy a locomotive used since the last look. The game may have started a new fuel.
local function get_used(locomotive, before)
  local fuel, _, left, name = get_burning(locomotive.burner)
  local was = before and before.left or 0
  if not fuel then return was end
  if before and name == before.name and left <= was then return was - left end
  return was + math.max(0, prototypes.item[fuel].fuel_value - left)
end

-- The locomotives of one side that burn fuel. Those from other mods may not.
local function get_burners(locomotives)
  local list = {}
  for _, locomotive in pairs(locomotives) do
    if locomotive.burner then list[#list + 1] = locomotive end
  end
  return list
end

-- For how many ticks at full power one side pushed since the last look. All that have fuel push equally
-- hard, so this is the most of any of them.
local function get_full_ticks(entry, pushing)
  local ticks = 0
  for _, locomotive in ipairs(pushing) do
    if locomotive.valid then
      ticks = math.max(ticks, get_used(locomotive, entry.burning[locomotive.unit_number]) / get_use(locomotive))
    end
  end
  return math.min(ticks, game.tick - entry.last)
end

-- One side pushed, so the other side uses fuel for the power that it gave.
local function pay(entry, helping, full_ticks)
  if full_ticks == 0 then return end
  for _, locomotive in ipairs(helping) do
    if locomotive.valid and entry.helped[locomotive.unit_number] then
      use_fuel(locomotive, full_ticks * get_use(locomotive))
    end
  end
end

-- Both sides use fuel for the time since the last look. This also works when the train is gone, since it was
-- split or joined.
local function settle(entry)
  local front, back = entry.front_burners, entry.back_burners
  if not front then return end -- it is new, or from version 1.1.0
  -- Read both before anyone pays, since what a side pays is not for pushing.
  local front_ticks, back_ticks = get_full_ticks(entry, front), get_full_ticks(entry, back)
  pay(entry, back, front_ticks * entry.front)
  pay(entry, front, back_ticks * entry.back)
end

-- The push of a locomotive with the fuel that it burns now or next, and the top speed of that fuel. 0
-- if it can't burn any.
local function get_push(locomotive)
  local fuel, quality = get_burning(locomotive.burner)
  if not fuel then
    local stack = next_fuel(locomotive.burner)
    if not stack or not has_room(locomotive.burner) then return 0, 0 end
    fuel, quality = stack.name, stack.quality
  end
  local item = prototypes.item[fuel]
  local level = quality.level
  local multiplier = item.fuel_acceleration_multiplier + level * item.fuel_acceleration_multiplier_quality_bonus
  local top = item.fuel_top_speed_multiplier + level * item.fuel_top_speed_multiplier_quality_bonus
  return locomotive.prototype.get_max_energy_usage(locomotive.quality) * multiplier, top
end

-- The number of the largest one that is not more than want, or nil.
local function round_down(list, want)
  local found
  for i, value in ipairs(list) do
    if value <= want + 1e-6 then found = i end
  end
  return found
end

-- The copy from this list with the highest top speed that is not more than want, and that top speed. If
-- all have more, the one with the lowest.
local function choose_speed(list, level, want)
  local best, best_top
  for _, copy in ipairs(list) do
    local top = copy.top + level * copy.bonus
    local fits = top <= want + 1e-4
    if not best or (best_top > want + 1e-4 and top < best_top) or (fits and top > best_top) then
      best, best_top = copy, top
    end
  end
  return best.name, best_top
end

-- Gives the power of one side to the locomotives of the other side. Returns how much of it they got, 0
-- to 1, and adds those that gave some to helped. The steps are rounded down, so it is never more than what
-- the other side has. all_pushing and all_helping are how many locomotives the sides have, also those that
-- don't burn fuel.
local function boost(pushing, helping, all_pushing, all_helping, helped)
  local extra, own, pushes = 0, 0, {}
  local tops, top_sum, helpers, pushers = {}, 0, 0, 0
  for _, locomotive in ipairs(helping) do
    local push, top = get_push(locomotive)
    extra = extra + push
    top_sum = top_sum + top
    if push > 0 then
      helpers = helpers + 1
      helped[locomotive.unit_number] = true
    end
  end
  for i, locomotive in ipairs(pushing) do
    local fuel = get_burning(locomotive.burner)
    pushes[i], tops[i] = 0, 0
    if fuel and copies[fuel] then
      pushes[i], tops[i] = get_push(locomotive)
      pushers = pushers + 1
    end
    own, top_sum = own + pushes[i], top_sum + tops[i]
  end
  -- The game divides the sum of the top speeds on the side that pushes by the number on the side that has
  -- more. A locomotive without fuel counts as 1 in all of this. So this is what the sum of those with fuel
  -- must be to get the average of all.
  local empty = all_pushing - pushers
  local average = (top_sum + empty + all_helping - helpers) / (all_pushing + all_helping)
  local speed_left = average * math.max(all_pushing, all_helping) - empty
  local left = extra
  for i, locomotive in ipairs(pushing) do
    if pushes[i] > 0 then
      local step = round_down(STEPS, left / own)
      own = own - pushes[i]
      local fuel, quality, energy, name = get_burning(locomotive.burner)
      local new = fuel
      if step then
        left = left - pushes[i] * STEPS[step]
        new, tops[i] = choose_speed(copies[fuel][step], quality.level, speed_left / pushers)
      end
      speed_left, pushers = speed_left - tops[i], pushers - 1
      if new ~= name then set_burning(locomotive.burner, new, quality, energy) end
    else
      restore(locomotive)
    end
  end
  return extra > 0 and math.max(0, extra - left) / extra or 0
end

-- Adds the spare energy to the fuel of a locomotive, and starts the next one if there is little left.
-- What has no room yet stays spare.
local function refill(locomotive, early_ticks)
  local burner = locomotive.burner
  local fuel, _, left = get_burning(burner)
  local total, enough = (left or 0) + get_spare(locomotive), early_ticks * get_use(locomotive)
  while total <= enough do
    local new = light(locomotive)
    if not new then break end
    fuel, total = get_burning(burner), total + new
  end
  if not fuel then
    if burner.currently_burning then finish(burner) end -- it was used up, but there was no room
    return
  end
  local now = math.min(total, prototypes.item[fuel].fuel_value)
  if now ~= left then burner.remaining_burning_fuel = now end
  set_spare(locomotive, total - now)
end

-- How long until the next look at a train, at most period ticks. Each train has its own turn in the
-- period, so that they aren't all in the same tick.
local function get_wait(id, period)
  return period - (game.tick + id) % period
end

local function look_at(entry, id, tick)
  if entry.tick == tick then return end
  entry.tick = tick
  local queue = storage.mu_queue
  queue[tick] = queue[tick] or {}
  table.insert(queue[tick], id)
end

-- The id of the train whose locomotive this is, or nil.
local function get_train_id(entity)
  if entity and entity.valid and entity.type == "locomotive" then return entity.train.id end
end

-- The ids of the trains with a locomotive that this player looks at: its window is open, or it is under
-- the mouse.
local function get_watched(player)
  local opened = player.opened_gui_type == defines.gui_type.entity and player.opened or nil
  return get_train_id(opened), get_train_id(player.selected)
end

local function is_watched(id)
  for _, player in pairs(game.connected_players) do
    local opened, selected = get_watched(player)
    if opened == id or selected == id then return true end
  end
  return false
end

local function update(entry, id)
  local train, tick = entry.train, game.tick
  settle(entry)
  local sides = train.locomotives
  local front, back = get_burners(sides.front_movers), get_burners(sides.back_movers)
  entry.front_burners, entry.back_burners = front, back

  local state, stopped = train.state, train.speed == 0
  local manual = MANUAL[state]
  local waits = stopped and WAITS[state]
  -- Light the next fuel now, so that the train starts and goes on with full power.
  local early_ticks = EARLY_TICKS + id % EARLY_SPREAD
  if not waits and not (stopped and manual) then
    for _, side in ipairs({ front, back }) do
      for _, locomotive in ipairs(side) do refill(locomotive, early_ticks) end
    end
  end
  entry.helped = {}
  local all_front, all_back = #sides.front_movers, #sides.back_movers
  entry.front = boost(front, back, all_front, all_back, entry.helped)
  entry.back = boost(back, front, all_back, all_front, entry.helped)

  local wait = get_wait(id, MAX_WAIT)
  entry.last, entry.burning = tick, {}
  for _, side in ipairs({ front, back }) do
    for _, locomotive in ipairs(side) do
      local fuel, _, left, name = get_burning(locomotive.burner)
      if fuel then
        local unit, use = locomotive.unit_number, get_use(locomotive)
        entry.burning[unit] = { name = name, left = left }
        -- Until the next fuel must start, and before the game runs out of this one.
        local next_ticks = math.floor((left + get_spare(locomotive)) / use) - early_ticks + 1
        wait = math.min(wait, math.max(MIN_WAIT, next_ticks), math.max(1, math.floor(left / use) - 1))
      end
    end
  end
  if waits then
    entry.tick = nil
  elseif stopped and manual then
    look_at(entry, id, tick + (#train.passengers > 0 and DRIVER_WAIT or get_wait(id, PARKED_WAIT)))
  else
    -- The fuel bars go down smoothly while someone looks at them.
    look_at(entry, id, tick + (is_watched(id) and 1 or wait))
  end
end

local function add(train)
  local sides = train.locomotives
  if #sides.front_movers > 0 and #sides.back_movers > 0 then
    local entry = { train = train, last = game.tick, burning = {}, helped = {}, front = 0, back = 0 }
    for _, side in pairs(sides) do
      for _, locomotive in pairs(side) do
        local spare = get_spares()[locomotive.unit_number]
        if spare then spare.loose = nil end
      end
    end
    storage.mu_trains[train.id] = entry
    update(entry, train.id)
  else
    restore_train(train) -- it may be a part of a train that had both
    -- When a locomotive is copied, the game only copies what it burns after this.
    table.insert(storage.mu_new, train)
  end
end

local function find_all()
  for _, entry in pairs(storage.mu_trains or {}) do settle(entry) end
  storage.mu_trains, storage.mu_queue, storage.mu_new = nil, nil, nil
  local on = enabled()
  if on then storage.mu_trains, storage.mu_queue, storage.mu_new = {}, {}, {} end
  for _, train in pairs(game.train_manager.get_trains({})) do
    if on then add(train) else restore_train(train) end
  end
end

script.on_event(defines.events.on_train_created, function(event)
  local trains = storage.mu_trains
  if not trains then return end
  for _, id in pairs({ event.old_train_id_1 or false, event.old_train_id_2 or false }) do
    if id and trains[id] then
      settle(trains[id])
      trains[id] = nil
    end
  end
  add(event.train)
end)

script.on_event(defines.events.on_train_changed_state, function(event)
  local id = event.train.id
  local entry = storage.mu_trains and storage.mu_trains[id]
  if entry then update(entry, id) end
end)

-- Someone starts to look at a locomotive.
for _, name in ipairs({ "on_gui_opened", "on_selected_entity_changed" }) do
  script.on_event(defines.events[name], function(event)
    local trains = storage.mu_trains
    if not trains then return end
    local opened, selected = get_watched(game.get_player(event.player_index))
    for _, id in pairs({ opened or false, selected or false }) do
      local entry = id and trains[id]
      if entry and entry.tick and entry.tick > game.tick + 1 then look_at(entry, id, game.tick + 1) end
    end
  end)
end

-- The same as on_tick, which Keep Ingredients uses already.
script.on_nth_tick(1, function(event)
  local queue = storage.mu_queue
  if not queue then return end
  if #storage.mu_new > 0 then
    for _, train in ipairs(storage.mu_new) do
      if train.valid and not storage.mu_trains[train.id] then restore_train(train) end
    end
    storage.mu_new = {}
  end
  local ids = queue[event.tick]
  if not ids then return end
  queue[event.tick] = nil
  for _, id in ipairs(ids) do
    local entry = storage.mu_trains[id]
    if entry and entry.tick == event.tick then
      if entry.train.valid then update(entry, id) else storage.mu_trains[id] = nil end
    end
  end
end)

-- Adds the spare energy of locomotives in other trains, or in all of them while the setting is off.
script.on_nth_tick(MIN_WAIT, function()
  for unit, spare in pairs(storage.mu_spare or {}) do
    local locomotive = spare.locomotive
    if not locomotive.valid then
      storage.mu_spare[unit] = nil
    elseif spare.loose then
      local fuel, _, left = get_burning(locomotive.burner)
      local room = fuel and prototypes.item[fuel].fuel_value - left or 0
      if room > 0 then
        locomotive.burner.remaining_burning_fuel = left + math.min(room, spare.energy)
        spare.energy = spare.energy - room
        if spare.energy <= 0 then storage.mu_spare[unit] = nil end
      end
    end
  end
end)

-- control.lua calls these, since a mod can only have one handler for each.
return {
  find_all = find_all,
  on_setting_changed = function(event)
    if event.setting == SETTING then find_all() end
  end,
}
