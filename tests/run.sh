#!/usr/bin/env bash
# In-game test: runs a separate headless copy of Factorio with its own config and write-data
# folder (so it doesn't touch your saves or a running game), loads this pack and the
# friday-facts-test harness, and prints the harness's results. At the same time, it checks what needs
# a player with the friday-facts-player-test harness, on player.zip, an empty map that has one.
#   bash tests/run.sh [path/to/factorio.exe]      (SPACE_AGE=1 to also load Space Age,
#   CRAFT=false or DEAD=false to test with Craft Anywhere or Dead Tree Filter off,
#   FUELS=2500 for so many fuels that MU Locomotives can't work)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(dirname "$here")"
exe="${1:-/c/Program Files (x86)/Steam/steamapps/common/Factorio/bin/x64/factorio.exe}"
# Headless Factorio has no sound, and doesn't know this option.
audio=--disable-audio; [[ "$exe" == *.exe ]] || audio=
# One folder per combination of options, so different ones can run at the same time.
work="${TMPDIR:-/tmp}/friday-facts-test-${SPACE_AGE:-0}-${CRAFT:-true}-${DEAD:-true}-${FUELS:-300}"
rm -rf "$work" && mkdir -p "$work/mods" "$work/data"
win() { cygpath -m "$1" 2>/dev/null || echo "$1"; }
cat > "$work/config.ini" <<INI
[path]
read-data=__PATH__executable__/../../data
write-data=$(win "$work/data")
INI
cp -r "$repo" "$work/mods/friday-facts-that-never-were" && rm -rf "$work/mods/friday-facts-that-never-were/.git" "$work/mods/friday-facts-that-never-were/tests"
sed -i 's/"title": "\([^"]*\)"/"title": "\1 (experimental)"/' "$work/mods/friday-facts-that-never-were/info.json"
# Only a mod itself can change its map settings, and no script can click in the crafting menu or the
# quickbar or press a key, so the test copy gets a way for the harness to ask for these.
cat >> "$work/mods/friday-facts-that-never-were/control.lua" <<'LUA'
local craft_first = require("craft-first")
remote.add_interface("friday-facts-test-hook", {
  craft_first = function(player, recipe, count) craft_first(player, recipe, count) end,
  take_modules = function(player)
    script.get_event_handler("friday-facts-take-modules")({ player_index = player.index })
  end,
  quick_bar_clicked = function(player)
    local handler = script.get_event_handler(defines.events.on_player_set_quick_bar_slot)
    if handler then handler({ player_index = player.index }) end
  end,
  set = function(name, value) settings.global[name] = { value = value } end,
  -- The energy that MU Locomotives keeps for a locomotive until there is room for it.
  mu_spare = function(unit)
    local spare = (storage.mu_spare or {})[unit]
    return spare and spare.energy or 0
  end,
  mu_most_at_once = function()
    local most = 0
    for _, ids in pairs(storage.mu_queue) do most = math.max(most, #ids) end
    return most
  end,
})
LUA
cp -r "$here/friday-facts-test" "$work/mods/friday-facts-test"
cat > "$work/mods/friday-facts-test/settings-updates.lua" <<LUA
-- Checks the startup settings' defaults, then sets what this run tests.
for name, want in pairs({
  ["friday-facts-dead-tree-filter"] = { false, ${DEAD:-true} },
  ["friday-facts-craft-anywhere"] = { false, ${CRAFT:-true} },
}) do
  local setting = data.raw["bool-setting"][name]
  assert(setting.default_value == want[1], name .. " has the wrong default")
  setting.default_value = want[2]
end
LUA
sa=false; [ "${SPACE_AGE:-0}" = 1 ] && sa=true
cat > "$work/mods/mod-list.json" <<JSON
{"mods":[{"name":"base","enabled":true},{"name":"quality","enabled":true},
{"name":"recycler","enabled":true},
{"name":"elevated-rails","enabled":$sa},{"name":"space-age","enabled":$sa},{"name":"friday-facts-that-never-were","enabled":true},{"name":"friday-facts-test","enabled":true}]}
JSON
cfg="$(win "$work/config.ini")"; mods="$(win "$work/mods")"; save="$(win "$work/test.zip")"

# The player test has its own folder, so both can run at once. It never loads Space Age.
pwork="$work/player"
mkdir -p "$pwork/mods" "$pwork/data"
sed "s|^write-data=.*|write-data=$(win "$pwork/data")|" "$work/config.ini" > "$pwork/config.ini"
cp -r "$work/mods/friday-facts-that-never-were" "$here/friday-facts-player-test" "$pwork/mods/"
echo "return ${FUELS:-300}" > "$pwork/mods/friday-facts-player-test/fuels.lua"
echo '{"mods":[{"name":"base","enabled":true},{"name":"quality","enabled":true},{"name":"recycler","enabled":true},{"name":"friday-facts-that-never-were","enabled":true},{"name":"friday-facts-player-test","enabled":true}]}' > "$pwork/mods/mod-list.json"
"$exe" --config "$(win "$pwork/config.ini")" --mod-directory "$(win "$pwork/mods")" --benchmark "$(win "$here/player.zip")" \
  --benchmark-ticks 500 $audio > "$pwork/bench.log" 2>&1 &
player_test=$!

"$exe" --config "$cfg" --mod-directory "$mods" --create "$save" > "$work/create.log" 2>&1 \
  || { tail -20 "$work/create.log"; exit 1; }
"$exe" --config "$cfg" --mod-directory "$mods" --benchmark "$save" --benchmark-ticks 4200 \
  $audio > "$work/bench.log" 2>&1 && status=0 || status=$?
wait "$player_test" && player_status=0 || player_status=$?

# The game must also end without an error, since a script can still fail after the last check.
failed=0
for run in "$status $work friday-facts-test" "$player_status $pwork friday-facts-player-test"; do
  code="${run%% *}" name="${run##* }"
  folder="${run#* }" folder="${folder% *}"
  out="$folder/data/script-output/$name.txt"
  echo "== $name"
  if [ -f "$out" ]; then cat "$out"; else echo "no results"; fi
  if [ "$code" != 0 ] || [ "$(tail -n 1 "$out" 2>/dev/null)" != "RESULT PASS" ]; then
    failed=1
    echo "FAILED: the game ended with code $code; see $folder/bench.log"
    tail -40 "$folder/bench.log"
  fi
done
exit $failed
