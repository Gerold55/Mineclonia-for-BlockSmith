# Village buildings

Every building of a village is one file in this folder, listed in `../village.json`.
Edit a file, or add your own, then restart the game. Only land not yet generated shows the change.

## Two ways to make one

**1. Build it in the game.** Turn on the WorldEdit mod (Create World -> Mods), build your house in creative with its
**front (door side) facing north**, select it with the wand *including the floor layer*, type `//save myhouse`, then copy
`schematics/mineclonia/myhouse.json` (in the BlockSmith folder) here and add it to `../village.json`.

**2. Write it by hand** (`blocksmith:layers`, see any file here):

- `palette` gives each character a block. A block with a direction takes `"facing"`: `front`, `back`, `left`, `right`
  (left and right as in the file). A door faces `back`, into the house.
- `layers` go from the floor up. In each layer the first row is the front, by the road.
- `.` is usually air (clears the space); a **space** leaves what is already there.
- `wheat_random` plants wheat of any age.

## village.json

| key | meaning |
|---|---|
| `count` | how many every village gets (in the order listed, while there is room) |
| `extra` | how often it fills a spare plot, against the other `extra` numbers |
| `job` | a villager who lives there: farmer, butcher, smith, librarian or priest (a list takes turns) |
| `loot` | chests in it are filled from `mcl:chests/<loot>` |
| `below` | layers that go under the ground (the well uses 4) |
| `desert_swap` | blocks replaced in desert villages |

Bigger buildings need more flat room: up to about 9 wide and 9 deep fits the road plots.
