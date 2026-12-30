-- As many fuels as a very large set of mods could have. MU Locomotives makes copies of each, and the game
-- has a limit of 65535 items.
for i = 1, 300 do
  local fuel = table.deepcopy(data.raw.item.coal)
  fuel.name = "friday-facts-fuel-" .. i
  data:extend({ fuel })
end
