# Friday Facts That Never Were

A Factorio mod with nine small features. Each has its own setting, except those that only work with
a hotkey.

The rules, Factorio notes and release steps shared by all mods are in `../AGENTS.md`. Read that file too.

## Testing

`bash tests/run.sh` tests the mod in the real game, without a window and without touching your own
saves, mods or settings. Run it after every change to the code or the settings. These options go in
front of the command:

- `SPACE_AGE=1` also loads Space Age. It checks that recipes work on other planets, and that the rules
  for where you can build stay the same.
- `CRAFT=false` and `DEAD=false` test with Craft Anywhere or Dead Tree Filter off.
- `FUELS=2500` adds so many fuels that MU Locomotives can't make copies. It checks that the feature then
  does nothing.

`tests/friday-facts-test` checks inserters, tree filters, empty drills, kept ingredients and MU locomotives.
`tests/friday-facts-player-test` checks mining an inserter by hand, crafting first, taking modules,
the inventory slots for planners and the fuel bars of MU locomotives, with a real player. It also
adds 300 fuels (or `FUELS`), to check that the game still starts with that many.
