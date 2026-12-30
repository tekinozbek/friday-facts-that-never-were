-- Startup settings change prototypes, so they need a restart. Runtime ones belong to the map.
-- Features that only work with a hotkey have no setting, since players can remove the key instead.
data:extend({
  {
    type = "bool-setting",
    name = "friday-facts-dead-tree-filter",
    setting_type = "startup",
    default_value = false,
    order = "a",
  },
  {
    type = "bool-setting",
    name = "friday-facts-craft-anywhere",
    setting_type = "startup",
    default_value = false,
    order = "b",
  },
  {
    type = "bool-setting",
    name = "friday-facts-tidy-inserters",
    setting_type = "runtime-global",
    default_value = true,
    order = "a",
  },
  {
    type = "bool-setting",
    name = "friday-facts-mark-empty-drills",
    setting_type = "runtime-global",
    default_value = false,
    order = "b",
  },
  {
    type = "bool-setting",
    name = "friday-facts-free-planner-slots",
    setting_type = "runtime-global",
    default_value = false,
    order = "c",
  },
  {
    type = "bool-setting",
    name = "friday-facts-keep-ingredients",
    setting_type = "runtime-global",
    default_value = false,
    order = "d",
  },
  {
    type = "bool-setting",
    name = "friday-facts-mu-locomotives",
    setting_type = "runtime-global",
    default_value = false,
    order = "e",
  },
})
