-- Tests MU Locomotives. Each case is a train on its own track, and most are compared with a train whose
-- locomotives all face forward, which the game itself gives the full power.
-- control.lua calls setup once and on_tick every tick after that.

local SETTING = "friday-facts-mu-locomotives"
local START, LOOK, OFF = 200, 700, 760
local WEST_END, EAST_END = -399, 399
local COAL, ROCKET, STRONG = "coal", "rocket-fuel", "friday-facts-strong-locomotive"
local ASHES, TINY = "friday-facts-ash-fuel", "friday-facts-tiny-fuel"

local check, s, cases

local function set(value) remote.call("friday-facts-test-hook", "set", SETTING, value) end

-- layout: from the front (east), ">" and "<" are locomotives that face east and west, "w" is a wagon.
-- options: fuel: for each locomotive, { name, count }, or false for none. The default is 50 coal.
--   engine: for each locomotive, its name. quality: the same for its quality.
--   full: the slots for what is left of burned fuel are full in the second locomotive.
--   west: goes west. off: starts at once, before the setting is on. drive: a character drives it.
local definitions = {
  { "off_mu", ">wwww<", { off = true } },
  { "off_single", ">wwww<", { off = true, fuel = { { COAL, 50 }, false } } },
  { "pair", ">wwww>", {} },
  { "mu", ">wwww<", {} },
  { "mu_west", ">wwww<", { west = true } },
  { "dry", ">wwww<", { fuel = { { COAL, 50 }, false } } },
  { "three", ">>www>", {} },
  { "three_mu", ">>www<", {} },
  { "three_mu_west", ">>www<", { west = true } },
  { "three_west", "<<www<", { west = true } },
  { "middle", ">ww>ww>", {} },
  { "middle_mu", ">ww<ww>", {} },
  { "mixed", ">wwww>", { fuel = { { COAL, 50 }, { "nuclear-fuel", 1 } } } },
  { "mixed_mu", ">wwww<", { fuel = { { COAL, 50 }, { "nuclear-fuel", 1 } } } },
  { "mixed_mu_west", ">wwww<", { west = true, fuel = { { COAL, 50 }, { "nuclear-fuel", 1 } } } },
  { "fuels", ">>www>", { fuel = { { COAL, 50 }, { ROCKET, 5 }, { COAL, 50 } } } },
  { "fuels_west", "<<www<", { west = true, fuel = { { COAL, 50 }, { ROCKET, 5 }, { COAL, 50 } } } },
  { "fuels_mu", "<<www>", { fuel = { { COAL, 50 }, { ROCKET, 5 }, { COAL, 50 } } } },
  { "fuels_mu_west", "<<www>", { west = true, fuel = { { COAL, 50 }, { ROCKET, 5 }, { COAL, 50 } } } },
  { "rocket", "<www<<<", { west = true, fuel = { { ROCKET, 5 }, { ROCKET, 5 }, { ROCKET, 5 }, { ROCKET, 5 } } } },
  { "rocket_mu", "<www>>>", { west = true, fuel = { { ROCKET, 5 }, { ROCKET, 5 }, { ROCKET, 5 }, { ROCKET, 5 } } } },
  { "strong", ">wwww>", { engine = { "locomotive", STRONG } } },
  { "strong_mu", ">wwww<", { engine = { "locomotive", STRONG } } },
  { "legendary", ">wwww>", { quality = { "normal", "legendary" } } },
  { "legendary_mu", ">wwww<", { quality = { "normal", "legendary" } } },
  { "ash_mu", ">wwww<", { engine = { STRONG, STRONG }, fuel = { { ASHES, 20 }, { ASHES, 20 } } } },
  { "runs_dry", ">wwww<", { fuel = { { COAL, 50 }, { COAL, 1 } } } },
  { "driven_pair", ">wwww>", { drive = true } },
  { "driven_mu", ">wwww<", { drive = true } },
  { "driven_back", ">wwww<", { drive = true, reverse = true } },
  { "split", ">wwww<", {} },
  { "half_dry", ">>www>", { fuel = { { COAL, 50 }, false, { COAL, 50 } } } },
  { "half_dry_mu", ">>www<", { fuel = { { COAL, 50 }, false, { COAL, 50 } } } },
  { "help_dry", "<www<<", { west = true, fuel = { { COAL, 50 }, { COAL, 50 }, false } } },
  { "help_dry_mu", "<www>>", { west = true, fuel = { { COAL, 50 }, { COAL, 50 }, false } } },
  { "rocket_dry", ">>www>", { fuel = { { ROCKET, 5 }, false, { ROCKET, 5 } } } },
  { "rocket_dry_mu", ">>www<", { fuel = { { ROCKET, 5 }, false, { ROCKET, 5 } } } },
  { "ash", ">wwww>", { fuel = { { COAL, 50 }, { ASHES, 20 } } } },
  { "ash_no_slot_mu", ">wwww<", { fuel = { { COAL, 50 }, { ASHES, 20 } } } },
  { "full", ">wwww>", { engine = { "locomotive", STRONG }, full = true, fuel = { { COAL, 50 }, { ASHES, 20 } } } },
  { "full_mu", ">wwww<", { engine = { "locomotive", STRONG }, full = true, fuel = { { COAL, 50 }, { ASHES, 20 } } } },
  { "five", ">w>>>>>", {} },
  { "five_mu", ">w<<<<<", {} },
  { "eight", ">w>>>>>>>>", {} },
  { "eight_mu", ">w<<<<<<<<", {} },
  { "tiny", ">wwww>", { fuel = { { TINY, 100 }, { TINY, 100 } } } },
  { "tiny_mu", ">wwww<", { fuel = { { TINY, 100 }, { TINY, 100 } } } },
  { "tiny_split", ">wwww<", { fuel = { { TINY, 100 }, { TINY, 100 } } } },
  { "last_ash", ">wwww>", { engine = { STRONG, STRONG }, fuel = { { ASHES, 20 }, { ASHES, 1 } } } },
  { "last_ash_mu", ">wwww<", { engine = { STRONG, STRONG }, fuel = { { ASHES, 20 }, { ASHES, 1 } } } },
  { "last_ash_full", ">wwww<", { engine = { STRONG, STRONG }, full = true, fuel = { { ASHES, 20 }, { ASHES, 1 } } } },
  { "refuel", ">www<<", { fuel = { { COAL, 50 }, { COAL, 50 }, false } } },
}

local function fuel_name(engine)
  local burning = engine.burner.currently_burning
  return burning and burning.name.name
end

local function energy(engine)
  local total = engine.burner.currently_burning and engine.burner.remaining_burning_fuel or 0
  for _, item in pairs(engine.burner.inventory.get_contents()) do
    total = total + item.count * prototypes.item[item.name].fuel_value
  end
  return total + remote.call("friday-facts-test-hook", "mu_spare", engine.unit_number)
end

local function spare(engine)
  return remote.call("friday-facts-test-hook", "mu_spare", engine.unit_number)
end

-- The energy of all locomotives in all trains.
local function all_energy()
  local total = 0
  for _, case in pairs(cases) do
    for _, engine in ipairs(case.engines) do total = total + energy(engine) end
  end
  return total
end

local function ashes(name)
  return cases[name].engines[2].burner.burnt_result_inventory.get_item_count("iron-ore")
end

local function build(i, layout, options)
  local y = (i - 26) * 8 + 1
  for x = WEST_END, EAST_END, 2 do
    s.create_entity({ name = "straight-rail", position = { x, y }, direction = defines.direction.east, force = "player" })
  end
  local west = options.west
  local stop = s.create_entity({
    name = "train-stop", position = { west and WEST_END + 6 or EAST_END - 6, west and y - 2 or y + 2 },
    direction = west and defines.direction.west or defines.direction.east, force = "player",
  })
  stop.backer_name = "friday-facts-mu-" .. i
  local front = options.drive and 20 or west and EAST_END - 20 or WEST_END + 20 + 7 * #layout
  local case = { y = y, engines = {}, fuel = {}, options = options, cars = {} }
  for k = 1, #layout do
    local kind, n = layout:sub(k, k), #case.engines + 1
    local engine = kind ~= "w"
    local car = s.create_entity({
      name = engine and (options.engine or {})[n] or engine and "locomotive" or "cargo-wagon",
      quality = engine and (options.quality or {})[n] or "normal",
      position = { front - 7 * (k - 1), y }, force = "player",
      direction = kind == "<" and defines.direction.west or defines.direction.east,
    })
    assert(car, "no place for " .. layout)
    case.cars[k] = car
    if engine then
      case.engines[n] = car
      local fuel = { COAL, 50 }
      if options.fuel then fuel = options.fuel[n] end
      if fuel then car.insert({ name = fuel[1], count = fuel[2] }) end
      case.fuel[n] = energy(car)
      if options.full and n == 2 then car.burner.burnt_result_inventory.insert({ name = "iron-ore", count = 1000 }) end
    end
  end
  assert(#case.cars[1].train.carriages == #layout, layout .. " is not one train")
  case.cars[1].train.schedule = { current = 1, records = { { station = stop.backer_name } } }
  if options.drive then
    case.driver = s.create_entity({ name = "character", position = { front, y + 3 }, force = "player" })
    case.engines[1].set_driver(case.driver)
  end
  return case
end

local function speed(name) return math.abs(cases[name].cars[1].train.speed) end
local function used(name, i) return (cases[name].fuel[i] - energy(cases[name].engines[i])) / 1e6 end

-- slower (optional): how much slower it may be, for speeds that no hidden fuel has exactly.
local function same_speed(name, reference, what, slower)
  local a, b = speed(name), speed(reference)
  check(b > 0.1 and a < b * 1.01 and a > b * (1 - (slower or 0.01)), ("MU: %s (speed %.3f, the game's %.3f)"):format(what, a, b))
end

local function uses(name, i, reference, j, what)
  local a, b = used(name, i), used(reference, j)
  check(b > 1 and math.abs(a - b) < b * 0.01, ("MU: %s (%.2f MJ, the game's %.2f MJ)"):format(what, a, b))
end

local function is_normal(name)
  for _, engine in ipairs(cases[name].engines) do
    if (fuel_name(engine) or ""):find("^friday%-facts%-mu") then return false end
  end
  return true
end

local steps = {
  [START] = function()
    check(settings.global[SETTING].value == false, "MU: off by default")
    check(speed("off_mu") > 0.05 and speed("off_mu") == speed("off_single") and is_normal("off_mu"),
      "MU: with the setting off, trains are as in the game")
    cases.off_single.start_speed = speed("off_single")
    set(true)
    for _, case in pairs(cases) do
      if not case.options.off and not case.driver then case.cars[1].train.manual_mode = false end
      case.driving = case.driver ~= nil
    end
  end,
  [START * 2] = function()
    -- Both have moved for the same time now.
    check(math.abs(speed("dry") - cases.off_single.start_speed) < 0.001, "MU: a locomotive without fuel gives no power")
  end,
  -- Turning the setting off and on doesn't change what the trains use in the end, which LOOK checks.
  [START + 33] = function()
    set(false) -- the locomotives pay for the time before here
    local before, kept = all_energy(), spare(cases.tiny_mu.engines[1])
    set(true)
    set(false)
    check(kept > 0 and math.abs(all_energy() - before) < 1,
      ("MU: turning it on and off again loses no fuel (%.0f J, %.0f J has no room yet)"):format(all_energy() - before, kept))
    set(true)
  end,
  [START + 60] = function()
    local case = cases.split
    check(not is_normal("split"), "MU: a train that is about to be split has the extra power")
    case.cars[3].disconnect_rolling_stock(defines.rail_direction.front)
    case.cars[3].disconnect_rolling_stock(defines.rail_direction.back)
    check(case.engines[1].train.id ~= case.engines[2].train.id and is_normal("split"),
      "MU: the parts of a split train lose the extra power at once")
    local a, b = used("split", 2), used("pair", 2)
    check(b > 0.5 and math.abs(a - b) < 0.021, ("MU: and the back one paid for its help until then (%.2f MJ, the game's %.2f MJ)"):format(a, b))

    case = cases.tiny_split
    local front, back = case.engines[1], case.engines[2]
    local schedule = front.train.schedule
    front.train.manual_mode = true -- both pay for the time before here
    local before, a_spare, b_spare = energy(front) + energy(back), spare(front), spare(back)
    local function same() return math.abs(energy(front) + energy(back) - before) < 1 end
    case.cars[3].disconnect_rolling_stock(defines.rail_direction.front)
    check(a_spare > 0 and b_spare > 0 and front.train.id ~= back.train.id and same(),
      "MU: both halves of a split train keep the fuel that has no room yet")
    case.cars[3].connect_rolling_stock(defines.rail_direction.front)
    check(front.train.id == back.train.id and same(), "MU: and so does the train when they are joined again")
    case.cars[3].disconnect_rolling_stock(defines.rail_direction.front)
    case.back_energy = energy(back)
    front.train.schedule = schedule
    front.train.manual_mode = false
  end,
  [START + 110] = function()
    local front, back = cases.tiny_split.engines[1], cases.tiny_split.engines[2]
    check(front.train.speed > 0 and spare(front) == 0, "MU: a train with one locomotive burns the fuel that had no room")
    check(math.abs(energy(back) - cases.tiny_split.back_energy) < 1, "MU: and the other half, which stands still, uses none")
  end,
  [START + 100] = function()
    -- As another mod or the map editor would.
    storage.mu_clone = cases.mu.engines[1].clone({ position = { -300, cases.driven_pair.y }, surface = s, force = "player" })
    check(not is_normal("mu") and storage.mu_clone ~= nil, "MU: a locomotive with the extra power was copied")
  end,
  [START + 105] = function()
    check(fuel_name(storage.mu_clone) == COAL, "MU: a copy of a locomotive has no extra power (" .. tostring(fuel_name(storage.mu_clone)) .. ")")
    storage.mu_clone.destroy()
    local most = remote.call("friday-facts-test-hook", "mu_most_at_once")
    check(most <= 5, "MU: the trains are not all looked at in the same tick (at most " .. most .. ")")
  end,
  [START + 350] = function()
    local case = cases.refuel
    case.engines[3].insert({ name = COAL, count = 10 })
    local before = energy(case.engines[3])
    case.cars[1].train.manual_mode = true -- the mod looks at the train now
    case.cars[1].train.manual_mode = false
    check(energy(case.engines[3]) == before, "MU: a locomotive that just got fuel doesn't pay for the time before")
  end,
  [LOOK] = function()
    same_speed("mu", "pair", "a locomotive at each end, as fast as two forward")
    same_speed("mu_west", "pair", "the same in the other direction")
    same_speed("three_mu", "three", "two forward and one back")
    same_speed("three_mu_west", "three_west", "one forward and two back")
    same_speed("middle_mu", "middle", "one in the middle that faces back")
    same_speed("driven_mu", "driven_pair", "driven by hand")
    same_speed("driven_back", "driven_pair", "driven by hand in reverse")
    check(speed("off_mu") > speed("off_single") * 1.1, "MU: turning it on helps trains that already move")
    same_speed("mixed_mu_west", "mixed", "coal and nuclear fuel, when the nuclear one pushes")
    same_speed("fuels_mu", "fuels", "two coal and one rocket fuel, when one coal pushes")
    same_speed("fuels_mu_west", "fuels_west", "two coal and one rocket fuel, when coal and rocket fuel push")
    same_speed("rocket_mu", "rocket", "one forward and three back with rocket fuel")
    same_speed("mixed_mu", "mixed", "coal and nuclear fuel, when the coal one pushes")
    same_speed("strong_mu", "strong", "a stronger one that faces back")
    same_speed("legendary_mu", "legendary", "a legendary one that faces back")
    same_speed("half_dry_mu", "half_dry", "two forward, one of them empty, and one back")
    same_speed("help_dry_mu", "help_dry", "one forward and two back, one of them empty")
    same_speed("rocket_dry_mu", "rocket_dry", "the same as two forward with an empty one and rocket fuel", 0.03)
    same_speed("ash_no_slot_mu", "ash", "a fuel with something left, and no slot for that")
    same_speed("full_mu", "full", "a locomotive stops helping when its slots for burned fuel are full")
    same_speed("five_mu", "five", "one forward and five back")
    same_speed("eight_mu", "eight", "one forward and eight back")
    same_speed("tiny_mu", "tiny", "a fuel with little energy")
    -- When a train changes its state, the other side uses its fuel up to that moment.
    for _, case in pairs(cases) do
      if not case.driver then case.cars[1].train.manual_mode = true end
      case.driving = false
    end
  end,
  [LOOK + 1] = function()
    check(ashes("last_ash") == 1 and ashes("last_ash_mu") == 1 and not fuel_name(cases.last_ash_mu.engines[2]),
      ("MU: the last fuel leaves something too (%d, the game's %d)"):format(ashes("last_ash_mu"), ashes("last_ash")))
    check(ashes("last_ash_full") == 1, "MU: and once if it had to wait for room (" .. ashes("last_ash_full") .. ")")
    uses("mu", 1, "pair", 1, "the front locomotive uses its own fuel")
    uses("mu", 2, "pair", 2, "the back locomotive uses its own fuel")
    uses("mu_west", 1, "pair", 1, "the back locomotive uses its own fuel in the other direction")
    uses("mu_west", 2, "pair", 2, "and the front one uses only its own")
    uses("three_mu_west", 3, "three_west", 3, "one that gets the power of two uses only its own fuel")
    uses("three_mu", 3, "three", 3, "one back uses as much as one forward")
    uses("three_mu_west", 1, "three_west", 1, "each of two back uses as much as one forward")
    uses("strong_mu", 2, "strong", 2, "a locomotive that wastes fuel wastes it here too")
    uses("legendary_mu", 2, "legendary", 2, "a legendary locomotive uses its own fuel")
    uses("driven_back", 1, "driven_pair", 1, "driven in reverse, the front locomotive uses fuel")

    uses("half_dry_mu", 3, "half_dry", 3, "one back pays in full when one of two that push is empty")
    uses("ash_no_slot_mu", 2, "ash", 2, "one with no slot for what is left of its fuel pays too")
    uses("five_mu", 1, "five", 1, "one that gets the power of five uses only its own fuel")
    uses("five_mu", 4, "five", 4, "and each of the five uses its own")
    uses("tiny_mu", 1, "tiny", 1, "no fuel is lost between two small pieces")
    uses("tiny_mu", 2, "tiny", 2, "and none in the one that helps")

    check(used("runs_dry", 2) == 4 and is_normal("runs_dry"),
      "MU: a locomotive that ran out of fuel stops helping")
    for i, engine in ipairs(cases.ash_mu.engines) do
      local kept = engine.burner.burnt_result_inventory.get_item_count("iron-ore")
      local gone = 20 - engine.burner.inventory.get_item_count(ASHES) - 1 -- one still burns
      check(gone > 2 and kept == gone, ("MU: locomotive %d keeps what is left of burned fuel (%d of %d)"):format(i, kept, gone))
    end
  end,
  [START + 440] = function()
    local burner = cases.last_ash_full.engines[2].burner
    check(energy(cases.last_ash_full.engines[2]) == 0 and fuel_name(cases.last_ash_full.engines[2]) == ASHES,
      "MU: with no room for what is left of the last fuel, it waits")
    burner.burnt_result_inventory.clear()
  end,
  [OFF] = function()
    check(not is_normal("mu"), "MU: a train has the extra power while the setting is on")
    set(false)
    local normal = true
    for name in pairs(cases) do normal = normal and is_normal(name) end
    check(normal, "MU: after turning it off, all locomotives burn normal fuel")
    game.delete_surface(s)
    cases = nil
  end,
}

return {
  setup = function(check_function)
    check = check_function
    s = game.create_surface("friday-facts-mu", { width = 900, height = 440 })
    s.generate_with_lab_tiles = true
    s.request_to_generate_chunks({ 0, 0 }, 14)
    s.force_generate_chunk_requests()
    cases = {}
    for i, definition in ipairs(definitions) do cases[definition[1]] = build(i, definition[2], definition[3]) end
    for _, case in pairs(cases) do
      if case.options.off then case.cars[1].train.manual_mode = false end
    end
  end,
  on_tick = function(tick)
    for _, case in pairs(cases or {}) do
      if case.driving then
        local acceleration = case.options.reverse and "reversing" or "accelerating"
        case.driver.riding_state = {
          acceleration = defines.riding.acceleration[acceleration], direction = defines.riding.direction.straight,
        }
      end
    end
    if cases and steps[tick] then
      local good, err = pcall(steps[tick])
      if not good then check(false, "MU at tick " .. tick .. ": " .. tostring(err)) end
    end
  end,
}
