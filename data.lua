-- Free Planner Slots: the technology that gives the slots, one for each level after the first.
-- planner-slots.lua sets its level. Players never see or research it.
data:extend({
  {
    type = "technology",
    name = "friday-facts-planner-slots",
    localised_name = { "mod-setting-name.friday-facts-free-planner-slots" },
    localised_description = { "mod-setting-description.friday-facts-free-planner-slots" },
    icon = "__base__/graphics/technology/toolbelt.png",
    icon_size = 256,
    hidden = true,
    hidden_in_factoriopedia = true,
    enabled = false,
    visible_when_disabled = false,
    max_level = "infinite",
    effects = { { type = "character-inventory-slots-bonus", modifier = 1, hidden = true } },
    unit = { count_formula = "1000", time = 60, ingredients = { { "automation-science-pack", 1 } } },
  },
})

-- Craft First: the game's clicks for crafting 1, 5 and all, with Control added (Command on a Mac).
-- craft-first.lua does the work.
for name, keys in pairs({ ["1"] = "mouse-button-1", ["5"] = "mouse-button-2", all = "SHIFT + mouse-button-1" }) do
  data:extend({
    {
      type = "custom-input",
      name = "friday-facts-craft-first-" .. name,
      key_sequence = "COMMAND + " .. keys,
      include_selected_prototype = true,
      order = name,
    },
  })
end

-- Take Modules: middle click sets slot filters in the game, but nothing uses it with Alt.
-- take-modules.lua does the work.
data:extend({ { type = "custom-input", name = "friday-facts-take-modules", key_sequence = "ALT + mouse-button-3" } })
