-- Remove Empty Drills (part of Friday Facts That Never Were)
--
-- When a mining drill's last resource runs out, orders its deconstruction so construction robots
-- pick it up. Off by default (map setting). It works from the game's depletion event and not a
-- periodic scan, so a drill gets marked once and a cancelled order stays cancelled. The one scan is
-- when the setting is turned on, for drills that ran dry before that.
--
-- Drills pass fluid on to their neighbours, so an empty one may be all that connects a drill on
-- uranium to its sulfuric acid. Such a drill waits until nothing depends on it. Only waiting drills are
-- looked at again from time to time, since any new pipe can make them unneeded.

local SETTING = "friday-facts-mark-empty-drills"
local RECHECK_TICKS = 300 -- how often to look at one of the waiting drills again
-- A network with more entities than this is taken to have a source, even if none was found yet.
-- Before a drill that others depended on is let go, the search goes on for longer.
local BIG_NETWORK, HUGE_NETWORK = 200, 2000

local function enabled()
  return settings.global[SETTING].value
end

-- How far from a resource to look for drills: the largest mining radius of any drill at any quality,
-- plus the largest offset of a mining area from its drill. The offset can't be read at runtime, so
-- data-final-fixes.lua passes it on.
local max_reach
local function get_max_reach()
  if not max_reach then
    max_reach = 0
    for _, drill in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "mining-drill" } })) do
      for _, quality in pairs(prototypes.quality) do
        max_reach = math.max(max_reach, drill.get_mining_drill_radius(quality) or 0)
      end
    end
    max_reach = max_reach + prototypes.mod_data["friday-facts-drills"].data.max_offset
  end
  return max_reach
end

-- Ghosts of drills and pipes count too: robots may still build them. These read an entity or its ghost.
local function get_type(entity)
  return entity.type == "entity-ghost" and entity.ghost_type or entity.type
end
local function get_prototype(entity)
  return entity.type == "entity-ghost" and entity.ghost_prototype or entity.prototype
end

-- What there is to know about a drill prototype, by name:
--   all: names of the resources it can mine, as a list
--   with_fluid: those of them that take a fluid (such as uranium). A drill without a fluid input can't
--     mine these.
--   can_mine: the same as all, as a set
--   burns_fluid: whether it runs on a fluid, such as steam (only in other mods)
--   gives_fluid: whether fluid comes out of it (pumpjacks)
local drill_info = {}
local function get_info(drill)
  local prototype = get_prototype(drill)
  local info = drill_info[prototype.name]
  if not info then
    info = {
      all = {}, with_fluid = {}, can_mine = {},
      burns_fluid = prototype.fluid_energy_source_prototype ~= nil, gives_fluid = false,
    }
    local inputs = info.burns_fluid and -1 or 0 -- the box for its fuel is among them
    for _, box in pairs(prototype.fluidbox_prototypes) do
      -- "none" on the electric mining drill
      if box.production_type == "output" then info.gives_fluid = true else inputs = inputs + 1 end
    end
    local categories = prototype.resource_categories or {}
    for name, resource in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "resource" } })) do
      local needs_fluid = resource.mineable_properties.required_fluid ~= nil
      if categories[resource.resource_category] and (inputs > 0 or not needs_fluid) then
        info.all[#info.all + 1] = name
        info.can_mine[name] = true
        if needs_fluid then info.with_fluid[#info.with_fluid + 1] = name end
      end
    end
    drill_info[prototype.name] = info
  end
  return info
end

-- Whether any of the named resources is left in the drill's area. depleted (optional) is a resource
-- that is running out right now and still exists during its event. The drill's own filter is ignored:
-- a drill standing on ore it is set not to mine isn't empty.
local function has_resource(drill, names, depleted)
  if #names == 0 then return false end
  local left = drill.surface.find_entities_filtered({ name = names, area = drill.mining_area, limit = 2 })
  for _, resource in pairs(left) do
    if resource ~= depleted then return true end
  end
  return false
end

local function is_empty(drill, depleted)
  local names = get_info(drill).all
  -- A drill with no resource to its name does something else in its mod, so leave it alone.
  return #names > 0 and not has_resource(drill, names, depleted)
end

local function needs_fluid(drill, depleted)
  local info = get_info(drill)
  return has_resource(drill, info.burns_fluid and info.all or info.with_fluid, depleted)
end

-- What fluid flows through, and whether it could also be where the fluid comes from. Any other
-- entity could be a source too, but fluid doesn't flow on through it.
local FLOWS_THROUGH = {
  ["pipe"] = true, ["pipe-to-ground"] = true, ["valve"] = true, ["mining-drill"] = true,
  ["storage-tank"] = true, ["pump"] = true, ["infinity-pipe"] = true,
}
local NOT_A_SOURCE = { ["pipe"] = true, ["pipe-to-ground"] = true, ["valve"] = true }
local function is_source(entity, type)
  if type == "mining-drill" then return get_info(entity).gives_fluid end
  return not NOT_A_SOURCE[type]
end

-- What an entity's pipes connect to, ghosts included: a list of entities for each of its fluidboxes.
-- Entities marked for deconstruction are on their way out, so they don't count.
local function get_neighbours(entity)
  local boxes = {}
  for i = 1, entity.fluids_count do
    local found = {}
    -- fluidbox_neighbours would leave out ghosts. This is nil for a tank without pipe connections.
    for _, connection in pairs(entity.get_fluid_box_pipe_connections(i) or {}) do
      local target = connection.target
      if not target and connection.target_fluidbox_index then
        -- The ghost of something that was destroyed. The game doesn't say which one it is, and for an
        -- underground pipe it can be further away. Then the entity itself stands in for it.
        target = entity.surface.find_entities_filtered({
          type = "entity-ghost", position = connection.target_position, limit = 1,
        })[1] or entity
      end
      if target and target.unit_number and not target.to_be_deconstructed() then found[#found + 1] = target end
    end
    boxes[i] = found
  end
  return boxes
end

-- An entity that may still need fluid and would be cut off from a possible source of it if the given
-- drill were removed, or nil. It is a drill, a ghost, or a pipe that a ghost connects to. Also returns
-- how many entities it had to follow.
--
-- Without the drill, the network around it can fall apart into several sides. The drill is needed if
-- one side has a drill that needs fluid and another side has a source, or if a side with such a drill
-- has no source at all, because then its supply may only be interrupted. What a ghost will connect to
-- isn't known, so it counts as a drill that needs fluid.
--
-- All sides are followed at the same time, one entity each in turn. This way, a short row of drills
-- gives the answer before the pipes of a whole factory have been followed.
local function find_dependent(drill, depleted)
  local followed = 0
  for _, neighbours in pairs(get_neighbours(drill)) do
    local sides = {} -- by index. Each has a queue, the next index in it, and what it has: consumer, source
    local side_of = {} -- index in sides, by unit number of every entity found so far

    local function add(index, entity)
      local side = sides[index]
      if entity.type == "entity-ghost" then
        side.consumer = side.consumer or entity
      else
        side_of[entity.unit_number] = index
        side.queue[#side.queue + 1] = entity
      end
    end

    -- Follows the next entity of a side. If it leads to another side, the two are one.
    local function follow(index)
      local side = sides[index]
      local entity = side.queue[side.next]
      side.next = side.next + 1
      followed = followed + 1
      local type = entity.type
      side.source = side.source or is_source(entity, type)
      if type == "mining-drill" and not side.consumer and needs_fluid(entity, depleted) then side.consumer = entity end
      if not FLOWS_THROUGH[type] then return end
      for _, next_entities in pairs(get_neighbours(entity)) do
        for _, next_entity in pairs(next_entities) do
          local other_index = side_of[next_entity.unit_number]
          if next_entity == entity then
            side.consumer = side.consumer or entity -- a ghost that can't be found
          elseif next_entity == drill or other_index == index then -- nothing new
          elseif not other_index then
            add(index, next_entity)
          else
            local other = sides[other_index]
            for unit, i in pairs(side_of) do if i == other_index then side_of[unit] = index end end
            for i = other.next, #other.queue do side.queue[#side.queue + 1] = other.queue[i] end
            side.consumer, side.source = side.consumer or other.consumer, side.source or other.source
            sides[other_index] = nil
          end
        end
      end
    end

    -- A side that has been followed to its end is certain to be separate from the others.
    -- Returns whether the answer is known, and the answer.
    local function get_answer()
      local open, open_count, source_at_end = nil, 0, false
      for index, side in pairs(sides) do
        if side.queue[side.next] then
          open, open_count = side, open_count + 1
        else
          source_at_end = source_at_end or side.source
          if side.consumer and not side.source then return true, side.consumer end
          for other_index, other in pairs(sides) do
            if other_index ~= index then
              if side.consumer and other.source then return true, side.consumer end
              if side.source and other.consumer then return true, other.consumer end
            end
          end
        end
      end
      return open_count == 0
        or (open_count == 1 and not source_at_end and (open.source or #open.queue > BIG_NETWORK))
    end

    for _, entity in pairs(neighbours) do
      if entity == drill then return drill, followed end -- a ghost that can't be found
      if not side_of[entity.unit_number] then
        sides[#sides + 1] = { queue = {}, next = 1, consumer = nil, source = false }
        add(#sides, entity)
      end
    end
    local count = #sides
    while true do
      local known, dependent = get_answer()
      if dependent then return dependent, followed end
      if known then break end
      for index = 1, count do
        local side = sides[index]
        if side and side.queue[side.next] then follow(index) end
      end
    end
  end
  return nil, followed
end

-- Whether an entity is connected to a possible source without the given drill. Also returns how many
-- entities it had to follow.
local function has_source(start, without)
  local seen = { [without.unit_number] = true, [start.unit_number] = true }
  local queue, i = { start }, 1
  while queue[i] do
    local entity = queue[i]
    i = i + 1
    local type = get_type(entity)
    if i > HUGE_NETWORK or is_source(entity, type) then return true, i end
    if FLOWS_THROUGH[type] then
      for _, neighbours in pairs(get_neighbours(entity)) do
        for _, next_entity in pairs(neighbours) do
          local unit = next_entity.unit_number
          if not seen[unit] and next_entity.type ~= "entity-ghost" then
            seen[unit] = true
            queue[#queue + 1] = next_entity
          end
        end
      end
    end
  end
  return false, i
end

-- Empty drills that wait are looked at again when the drill they wait for no longer needs fluid, and
-- one by one from time to time.
--   storage.waiting: by unit number of a drill that needs fluid, the empty drills waiting for it.
--   storage.waits_for: by unit number of a waiting drill, the unit number of the one it waits for.
--   storage.places: by unit number of a waiting drill, where it is, because an upgrade makes a new drill
--     there, and the drill it waits for.
--   storage.recheck: unit numbers of the waiting drills still to look at in this round.
--   storage.recheck_pause: how many times to skip that, after a look that took long.
local function reset_waiting()
  storage.waiting, storage.waits_for, storage.places, storage.recheck = {}, {}, {}, {}
  storage.recheck_pause = nil
end

local function prepare_storage()
  for _, name in ipairs({ "waiting", "waits_for", "places", "recheck" }) do storage[name] = storage[name] or {} end
end

local function wait_for(drill, dependent)
  local unit, dependent_unit = drill.unit_number, dependent.unit_number
  local group = storage.waiting[dependent_unit]
  if not group then
    group = {}
    storage.waiting[dependent_unit] = group
  end
  group[unit] = drill
  storage.waits_for[unit] = dependent_unit
  storage.places[unit] = { surface = drill.surface, position = drill.position, dependent = dependent }
  script.register_on_object_destroyed(drill)
  script.register_on_object_destroyed(dependent) -- to look again if it's removed before it runs dry
end

local function stop_waiting(unit)
  local dependent_unit = storage.waits_for[unit]
  local group = storage.waiting[dependent_unit]
  if group then
    group[unit] = nil
    if not next(group) then storage.waiting[dependent_unit] = nil end
  end
  storage.waits_for[unit], storage.places[unit] = nil, nil
end

-- Marks an empty drill, or has it wait while another drill gets its fluid through it. dependent is that
-- other drill, if it's already known.
local function mark_if_empty(drill, depleted, dependent)
  if storage.waits_for[drill.unit_number] or drill.to_be_deconstructed() or not is_empty(drill, depleted) then
    return
  end
  dependent = dependent or find_dependent(drill, depleted)
  if dependent then
    wait_for(drill, dependent)
  else
    drill.order_deconstruction(drill.force)
  end
end

-- Called when the drill with this unit number no longer needs fluid, or is gone.
local function release_waiting(unit, depleted)
  local group = storage.waiting[unit]
  if not group then return end
  storage.waiting[unit] = nil
  -- If that drill now waits too, the drills that fed it feed the one it waits for, so they can wait
  -- for the same one without being checked one by one.
  local next_dependent = storage.places[unit] and storage.places[unit].dependent
  if next_dependent and not next_dependent.valid then next_dependent = nil end
  for waiting_unit, drill in pairs(group) do
    if drill.valid then
      stop_waiting(waiting_unit)
      if next_dependent then wait_for(drill, next_dependent) else mark_if_empty(drill, depleted) end
    end
  end
end

local function overlaps(a, b)
  return a.left_top.x < b.right_bottom.x and b.left_top.x < a.right_bottom.x
    and a.left_top.y < b.right_bottom.y and b.left_top.y < a.right_bottom.y
end

local function mark_all()
  for _, surface in pairs(game.surfaces) do
    for _, drill in pairs(surface.find_entities_filtered({ type = "mining-drill" })) do
      if drill.valid then mark_if_empty(drill) end
    end
  end
end

script.on_event(defines.events.on_resource_depleted, function(event)
  if not enabled() then return end
  local resource = event.entity
  -- An infinite resource (crude oil) at its minimum yield keeps producing.
  if not resource.valid or resource.prototype.infinite_resource then return end
  prepare_storage()

  local pos, box, r = resource.position, resource.bounding_box, get_max_reach()
  local done = {} -- drills that others wait for and that no longer need fluid
  local area = { { pos.x - r, pos.y - r }, { pos.x + r, pos.y + r } }
  for _, drill in pairs(resource.surface.find_entities_filtered({ type = "mining-drill", area = area })) do
    -- A drill that can't mine this resource was empty before, so its order may have been cancelled.
    if drill.valid and overlaps(drill.mining_area, box) and get_info(drill).can_mine[resource.name] then
      if storage.waiting[drill.unit_number] and not needs_fluid(drill, resource) then
        done[#done + 1] = drill.unit_number
      end
      mark_if_empty(drill, resource)
    end
  end
  for _, unit in ipairs(done) do release_waiting(unit, resource) end
end)

-- A drill that others wait for is gone, or a waiting one is, or the ghost of either.
script.on_event(defines.events.on_object_destroyed, function(event)
  if not enabled() then return end
  prepare_storage()
  local unit = event.useful_id
  release_waiting(unit)
  local place = storage.places[unit]
  if not place then return end
  if storage.waits_for[unit] then stop_waiting(unit) else storage.places[unit] = nil end
  if not place.surface.valid then return end
  -- An upgrade leaves another drill in its place, and an attack leaves a ghost.
  for _, entity in pairs(place.surface.find_entities_filtered({
    type = { "mining-drill", "entity-ghost" }, position = place.position,
  })) do
    if entity.type == "mining-drill" then
      mark_if_empty(entity)
    elseif entity.ghost_type == "mining-drill" then
      storage.places[entity.unit_number] = { surface = place.surface, position = place.position }
      script.register_on_object_destroyed(entity)
    end
  end
end)

-- The next drill that still waits, or nil. Each one gets its turn once in a round.
local function get_next_waiting()
  local queue = storage.recheck
  for round = 1, 2 do
    while queue[1] do
      local unit = table.remove(queue)
      local group = storage.waiting[storage.waits_for[unit]]
      local drill = group and group[unit]
      if drill and drill.valid then return drill end
    end
    if round == 1 then for unit in pairs(storage.waits_for) do queue[#queue + 1] = unit end end
  end
end

-- Looks at one waiting drill again: with a new pipe, the other drill may not need it any more.
script.on_nth_tick(RECHECK_TICKS, function()
  if not enabled() then return end
  prepare_storage()
  local pause = storage.recheck_pause or 0
  if pause > 0 then
    storage.recheck_pause = pause - 1
    return
  end
  local drill = get_next_waiting()
  if not drill then return end

  local dependent, followed = find_dependent(drill)
  local cut_off = false
  if not dependent then
    -- The other drill may be cut off only for a moment, while the player changes the pipes.
    local place = storage.places[drill.unit_number]
    local last = place and place.dependent
    if last and last.valid and last ~= drill and get_type(last) == "mining-drill" and needs_fluid(last) then
      local supplied, more = has_source(last, drill)
      cut_off, followed = not supplied, followed + more
    end
  end
  storage.recheck_pause = math.min(12, math.floor(followed / BIG_NETWORK)) -- a minute at most
  if cut_off then return end
  stop_waiting(drill.unit_number)
  mark_if_empty(drill, nil, dependent)
end)

-- control.lua calls these, since a mod can only have one handler for each.
return {
  -- Added to an existing save with the setting already on.
  on_init = function()
    prepare_storage()
    if enabled() then mark_all() end
  end,
  on_setting_changed = function(event)
    if event.setting ~= SETTING then return end
    reset_waiting()
    if enabled() then mark_all() end
  end,
}
