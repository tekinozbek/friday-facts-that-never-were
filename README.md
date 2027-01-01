# Friday Facts That Never Were

Nine small tweaks that should've been in the vanilla game. **Most are off by default**, so turn on what
you want under Settings > Mod settings. Craft First and Take Modules are always on, and you can change
their keys under Settings > Controls. You don't need any other mods.

| Feature | What it does | Default | Setting |
| --- | --- | --- | --- |
| [Tidy Inserters](#tidy-inserters) | When you mine an inserter, you also get the item it dropped on the ground. | On | Map |
| [Dead Tree Filter](#dead-tree-filter) | Adds "Dead tree" to the filters of the deconstruction planner. | **Off** | Startup |
| [Craft Anywhere](#craft-anywhere) | Removes planet and platform limits from recipes. | **Off** | Startup |
| [Remove Empty Drills](#remove-empty-drills) | Robots remove mining drills that have no ore left. | **Off** | Map |
| [Free Planner Slots](#free-planner-slots) | Blueprints and planners don't use up your inventory space. | **Off** | Map |
| [Keep Ingredients](#keep-ingredients) | When a circuit signal changes a recipe, ingredients that the new recipe needs too stay in the machine. | **Off** | Map |
| [MU Locomotives](#mu-locomotives) | Locomotives that face the other way help to move the train too. | **Off** | Map |
| [Craft First](#craft-first) | Control + click a recipe to craft it before the rest of the queue. | On | None |
| [Take Modules](#take-modules) | Alt + middle click a building to take all its modules. | On | None |

You need to restart the game after you change a Startup setting. You can change a Map setting while
you play. In multiplayer, Map settings are the same for everyone.

> **Before you uninstall**
>
> First, in Settings > Mod settings > Map:
>
> - **If you use Keep Ingredients:** turn it off, and wait until no machine is still changing its recipe. If
>   a machine is waiting for an inserter, empty its output yourself. If you don't, the ingredients that the
>   mod keeps for it are lost. Ingredients that don't fit in a machine fall on the ground next to it.
> - **If you use MU Locomotives:** turn it off. If you don't, some locomotives lose the piece of fuel that
>   they are burning. The fuel in their slots is safe.
>
> Then, in the game:
>
> - **If you use Free Planner Slots:** make some room in your inventory. The extra slots go away when you
>   remove the mod. Items that no longer fit fall on the ground next to your character, also for players
>   who are offline.
> - **If you use Craft Anywhere:** write down which machines have a recipe that isn't normally allowed where
>   they are. They lose it when you load the save, and installing the mod again doesn't bring it back.
> - **If you use Dead Tree Filter:** check the filters in your deconstruction planners. Without the mod,
>   "Tree" marks living and dead trees, and "Dead tree" marks only one of the five kinds of dead tree.
>
> Save the game, and then remove the mod.
>
> **If another mod gives your whole team more inventory slots:** those slots may go away too, even if
> you don't use Free Planner Slots. When you add or remove this mod, the game counts the team's
> bonuses again and only keeps the ones from research.

## Tidy Inserters

If an inserter has no belt, chest, or machine to drop into, it puts one item on the ground. When you
mine that inserter, the game leaves the item there. With this feature, you get the item too.

- It also works for robots and space platforms. Robots take the item to storage, and on a platform
  it goes to the hub.
- If a robot can't carry everything, the rest falls next to the inserter, and robots pick it up later.
- On a space platform, you also keep the item in the inserter's hand. Without this feature, the game
  deletes it if it is a material, such as a plate or a science pack.
- If the hub of the platform is full, the items stay on the ground until there is room.
- If you upgrade an inserter, the item on the ground stays there.
- Inserters that drop into a belt, chest, or machine work as usual.
- Only an item exactly where the inserter drops things is picked up. Other items nearby stay on the
  ground.

## Dead Tree Filter

This adds "Dead tree" to the filter menu of the deconstruction planner, under Environment. To remove
only dead trees, add it to the whitelist and turn "Trees/rocks only" off.

- "Tree" now means only living trees. Without this feature, it means dead trees too. Add both
  filters if you want both.
- "Trees/rocks only" still marks all trees.
- This also changes the planners you already have. Their "Tree" filters don't mark dead trees while
  the feature is on. They mark them again if you turn it off or uninstall the mod.
- Trees that lost their leaves from pollution are still living trees for the game.
- If you share a planner with a "Dead tree" filter, the other player needs this feature too. Without
  it, the filter marks only one of the five kinds of dead tree.

Dead trees are the five kinds of tree without leaves in the base game, and trees from other mods with
the word "dead" in their internal name, such as `dead-oak` or `oak_dead`.

## Craft Anywhere

In Space Age, some recipes only work in one place. For example, you can only make biochambers on
Gleba. With this feature, you can make them on Nauvis too. It removes the planet and platform limits
from all recipes, also those from other mods.

- The rules for where you can build stay the same. For example, you still can't put burner machines
  or regular chests on a space platform.
- Some recipes need a building that only works in one place. You still can't use those recipes
  anywhere else. For example, crushers can only be built in space, so you can only crush asteroids
  there.
- **Be careful when you turn it off.** When you load your save, machines lose recipes that are not
  allowed where they are. Turning the feature on again does not bring those recipes back.
- Without Space Age, this does nothing, unless another mod has recipes that only work in some places.

## Remove Empty Drills

When a mining drill has no ore left, it is marked for deconstruction, and your robots pick it up.

- When you turn this on, drills that are already empty are marked too, on all planets and platforms.
- Drills can pass sulfuric acid to each other. If a drill on uranium gets its acid through an empty
  drill, the empty one stays until it is not needed. It also stays while that drill gets no acid at
  all, or while a pipe or drill connected to it is still a ghost.
- If you give the other drill a new acid pipe, the empty one is marked later. The mod checks one of
  these drills at a time, usually every 5 seconds. With very many connected pipes and drills, it waits up
  to about a minute between two checks. So it can take a while if you have many of them.
- With hundreds of connected pipes and drills, the mod doesn't follow all of them to look for acid. It
  assumes that there is some. So an empty drill can be marked even if the other drill gets no acid.
- If a row of drills gets acid from both ends, an empty drill in it can stay, even when no other drill
  needs it. You can remove it yourself.
- **This only checks if other drills need the fluid.** If you send fluid through a drill to your
  factory, that drill can still be removed.
- A drill that stopped for another reason stays. Maybe it has no power, its output is full, or a
  filter from another mod makes it skip the ore.
- A burner drill can't mine uranium. If there is only uranium under it, it counts as empty.
- Pumpjacks on crude oil always stay, because oil wells never run out completely.
- Belts, poles, and pipes around the drill stay.

## Free Planner Slots

You get one more inventory slot for each blueprint, blueprint book, deconstruction planner, and upgrade
planner that you carry. You still see them in your inventory, but they don't use up your space. The
quickbar works as usual.

- **In multiplayer, everyone on your team gets the same number of extra slots:** as many as the player who
  needs the most. For example, if you carry 5 planners and a teammate carries 2, you both get 5.
- A planner in your hand counts too, so you can put it away even if your inventory is full. Other items
  can't take its slot while you hold it. In remote view they can, but then you get another slot when you
  go back to your character.
  A temporary planner, such as the one from Alt+D, doesn't count until you put it in your inventory or
  in the quickbar.
- If your inventory is full, you can't move a planner from a chest straight into it. Pick it up with
  the cursor first.
- Planners inside a blueprint book don't count. The book gets one slot.
- You never lose items. When a planner leaves your inventory, its extra slot goes too. If your inventory
  is full, the slot stays until you have room. In multiplayer, the team also keeps the slots that an
  offline player needs, until that player joins again and has room.
- If you move to another team, you get that team's slots at once. If your inventory is full, items that
  no longer fit fall on the ground next to you.
- It works together with research and with other mods that give you more inventory slots.
- The slots come from a hidden technology. You don't need to research it. If another mod shows a message
  when research is done, it may also show one for this technology.

## Keep Ingredients

When a circuit signal changes the recipe of a machine, the game ejects everything in it. The new recipe
only starts when inserters have taken all of it out. With this feature, ingredients that the new recipe
needs too stay in the machine.

For example, one machine makes speed, productivity, and efficiency modules. They all need green and red
circuits. These circuits now stay in the machine, and the next module starts as soon as the finished
one is taken out.

- Inserters still have to take out the finished products, and ingredients that the new recipe doesn't
  use. The machine waits for that. You don't see the kept ingredients in the machine while it waits.
- If you mine the machine while it waits, you get the kept ingredients too.
- Ingredients only stay if the new recipe has the same quality.
- If the new recipe has no room for all of them, the rest goes in later. You don't see it in the machine
  until then. When you turn this feature off, the rest falls on the ground next to the machine.
- If there is no signal for a new recipe, everything is ejected. Take out the finished products first. The
  ingredients only come out after that.
- You can stop a machine for a while by turning its signal off. When a signal comes back, the ingredients
  that are still in the output go back into the machine, if the new recipe needs them. What an inserter
  took out in the meantime doesn't come back. To keep the ingredients, set the inserter's filter to the
  products. If a new recipe doesn't use all of them, something else has to take out the rest.
- Fluids don't stay.
- This only works for machines with "Set recipe" turned on in their circuit settings. After you turn
  that on, it can take 5 seconds until the feature works for that machine.

## MU Locomotives

In the game, only locomotives that face the way the train is moving push it. If a train has a locomotive
at each end, the one that faces the other way does nothing. With this feature, all locomotives work
together, like the multiple-unit (MU) trains in real life. It doesn't matter if they are at the ends or
in the middle.

- A train with one locomotive at each end speeds up as fast as one with two locomotives that both face
  forward. It works in both directions, in automatic mode and when you drive.
- **All locomotives use fuel.** Each one uses its own, also when it faces the other way. A locomotive
  without fuel gives no power.
- At least one locomotive that faces the way the train is moving needs fuel. Without that, the train
  doesn't move, as in the normal game.
- A train still needs a locomotive that faces backward to drive backward in automatic mode.
- In the normal game, a train is also limited to a lower top speed if more locomotives face the other way.
  With this feature, those locomotives make up for it, if they have fuel. This works for up to 8
  locomotives that face the other way for each one that faces the way the train is moving. With more, the
  train is slower than one with all locomotives facing forward.
- You can mix fuels. As in the normal game, the top speed is the average of the fuels, but now of all
  locomotives, and not only of those that face the way the train is moving. So it is about the same
  in both directions.
- If the locomotives or their fuels are not the same, the train can be a little slower than one with all
  locomotives facing forward.
- It works with locomotives and fuels from other mods, but only with locomotives that burn fuel.
- You can turn it on or off at any time, also while trains are moving. When you turn it on, it works for
  all trains that you already have.
- This feature uses hidden copies of all train fuels. The mod adds them even when the feature is off. If
  your mods add very many fuels, there are fewer copies of each. Trains with mixed fuels or many
  locomotives can then be slower. With about 2000 fuels or more, there are no copies, and this feature
  does nothing.
- Trains with all locomotives facing the same way don't change.

## Craft First

New items normally go to the end of the crafting queue. In the crafting menu, hold Control (Command on a
Mac) when you click a recipe, and it goes to the front instead.

| Click | What it crafts first |
| --- | --- |
| Control + left click | 1 |
| Control + right click | 5 |
| Control + Shift + left click | As many as possible |

- You can change these clicks under Settings > Controls. If you don't want this feature, remove them there.
- If the recipe needs intermediate products, such as gears, they go to the front too.
- It only uses items that the rest of the queue doesn't need. Nothing in the queue is lost.
- The item that is being made right now waits, and starts again from the beginning later. You only lose
  the time already spent on that one item. If you craft more of the same item, it doesn't start again.
- If a recipe in the queue was disabled, for example by another mod, or can't be crafted on the planet
  you're on now, the new items go to the end instead.
- On a server, it only works if your permission group allows "Craft". If the group doesn't allow "Cancel
  craft", the new items go to the end.

## Take Modules

Hold Alt and middle click a building. All its modules go to your inventory, and you don't have to open
the building. It works for everything with module slots, such as assembling machines, mining drills, labs,
and beacons.

- You can change the key under Settings > Controls. If you don't want this feature, remove the key there.
- You must be close enough to open the building. It doesn't work from the map or remote view.
- If your inventory is full, the modules that don't fit stay in the building.
- On a server, it only works if your permission group allows "Open gui" and "Stack transfer".

## Credits

Two of the features come from ideas in other mods.

### Mined Inserters Don't Leave Items, by thesixthroc

**Tidy Inserters** is inspired by
[this mod](https://mods.factorio.com/mod/Mined-Inserters-Dont-Leave-Items). You can't use both mods
together, because they do the same job.

What is different:

| | Mined Inserters Don't Leave Items | Tidy Inserters |
| --- | --- | --- |
| A player mines the inserter | Yes | Yes |
| Construction robots remove it | No | Yes |
| A space platform removes it | No | Yes, and it also saves the item in the inserter's hand |
| Which item you get | Any item that touches the drop point | Only an item exactly at the drop point |
| How you get it | The player picks it up separately | Together with the inserter |

### Surface Restrictions? Never heard of them., by wretlaw120

The idea for **Craft Anywhere** comes from
[this mod](https://mods.factorio.com/mod/no_placement_restriction).

What is different: that mod removes the planet and platform limits for recipes and for buildings.
Craft Anywhere only removes them for recipes. You can use both mods together, but then the limits for
buildings are gone too.

If you want to switch from that mod to Craft Anywhere, turn Craft Anywhere on before you load your
save without the other mod. This way, your machines keep their recipes.

## License

[MIT](LICENSE)
