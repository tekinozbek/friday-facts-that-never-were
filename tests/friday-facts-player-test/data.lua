-- A recipe that only works on some planets, as in Space Age.
data:extend({ {
  type = "recipe",
  name = "friday-facts-planet-recipe",
  ingredients = { { type = "item", name = "iron-plate", amount = 1 } },
  results = { { type = "item", name = "iron-stick", amount = 1 } },
  surface_conditions = { { property = "pressure", min = 900, max = 1100 } },
} })

-- As many fuels as a very large set of mods could have. MU Locomotives makes copies of each, and the game
-- has a limit of 65535 items. run.sh writes how many.
for i = 1, require("fuels") do
  local fuel = table.deepcopy(data.raw.item.coal)
  fuel.name = "friday-facts-fuel-" .. i
  data:extend({ fuel })
end
