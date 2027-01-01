-- Permission groups (part of Friday Facts That Never Were)
--
-- On a server, an admin can stop a group of players from doing some actions. The game checks that for its
-- own actions, but not for what a mod does when a player presses one of its keys.

-- Whether the player may do all of these, which are names in defines.input_action. Tells them if not.
return function(player, ...)
  local group = player.permission_group
  for _, action in ipairs({ ... }) do
    if group and not group.allows_action(defines.input_action[action]) then
      player.create_local_flying_text({ text = { "friday-facts.no-permission" }, create_at_cursor = true })
      player.play_sound({ path = "utility/cannot_build" })
      return false
    end
  end
  return true
end
