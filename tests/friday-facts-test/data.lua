-- No drill in the base game or Space Age has a filter, but other mods' drills can. This gives the
-- burner drill one so the harness can check that case.
data.raw["mining-drill"]["burner-mining-drill"].filter_count = 1

-- A drill whose mining area is well away from its body, which other mods' drills can have.
local offset_drill = table.deepcopy(data.raw["mining-drill"]["electric-mining-drill"])
offset_drill.name = "friday-facts-offset-drill"
offset_drill.resource_searching_offset = { 0, -6 }

-- Drills on a well can also give a fluid that other drills need, as this one does with acid.
local acid_geyser = table.deepcopy(data.raw.resource["crude-oil"])
acid_geyser.name = "friday-facts-acid-geyser"
acid_geyser.autoplace = nil
acid_geyser.minable.results = { { type = "fluid", name = "sulfuric-acid", amount = 10 } }

-- A drill that runs on steam and passes it on to the next one.
local steam_drill = table.deepcopy(data.raw["mining-drill"]["electric-mining-drill"])
steam_drill.name = "friday-facts-steam-drill"
steam_drill.input_fluid_box = nil
steam_drill.energy_source = {
  type = "fluid",
  maximum_temperature = 500,
  scale_fluid_usage = true,
  fluid_box = {
    volume = 200,
    filter = "steam",
    production_type = "input-output",
    pipe_connections = {
      { flow_direction = "input-output", direction = defines.direction.west, position = { -1, 0 } },
      { flow_direction = "input-output", direction = defines.direction.east, position = { 1, 0 } },
    },
  },
}

-- Trees from another mod: one with the word "dead" in its name, and one without.
local dead_oak = table.deepcopy(data.raw.tree["dry-tree"])
dead_oak.name = "friday-facts-dead_oak"
local deadly_oak = table.deepcopy(data.raw.tree["dry-tree"])
deadly_oak.name = "friday-facts-deadly-oak"
data:extend({ offset_drill, acid_geyser, steam_drill, dead_oak, deadly_oak })
