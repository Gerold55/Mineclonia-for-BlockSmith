# Structures from files

`structures.json` lists the structures; each one's building is a file in `structures/`. Edit them, or add your own,
then restart the game. Only land not yet generated shows the change.

The desert pyramid, jungle temple and desert well are here. (Villages have their own files in `mcl_structures/data`.
Strongholds, mineshafts, dungeons and Nether fortresses are still worked out in code.)

## Making one

**Build it in the game.** Turn on the WorldEdit mod (Create World -> Mods), build it in creative with its **front
facing north**, select it with the wand including everything below ground, type `//save mytower`, then copy
`schematics/mineclonia/mytower.json` (in the BlockSmith folder) into `structures/` and add an entry below.

**Or write it by hand** (`blocksmith:layers`, see any file here):

- `palette` gives each character a block. A block with a direction takes `"facing"`: `front`, `back`, `left`, `right`.
- `layers` go from the bottom up. In each layer the first row is the front.
- `.` is usually air (clears the space); a **space** leaves what is already there.

## An entry in structures.json

| key | meaning |
|---|---|
| `name` | what `/locate <name>` finds (`group` too: `/locate temple`) |
| `file` | the building, in `structures/` |
| `biomes` | where it may stand: plains, forest, birch_forest, taiga, snowy_plains, desert, desert_hills, jungle, jungle_hills, swamp, mountains, ... |
| `spacing` | one try to each square region this many blocks across |
| `chance` | how likely a region is to have one (0 to 1) |
| `below` | layers that go under the ground |
| `ground` | `lowest` (the lowest ground under it), `door` (the ground before its front), `centre` or `water` (above the pools) |
| `wet` | `true` to let it stand where the ground is under water (a swamp) |
| `flat` | the most the ground may rise and fall under it |
| `size_check` | how far out from the middle the biome and the ground are checked |
| `loot` | which table fills its chests: one from `loot` below, or `mineshaft`, `stronghold`, `library`, `smithy` |
| `clear` | how far past its walls no tree grows |
| `rotate` | `false` to keep its front facing north |
| `avoid_villages` | `false` to let it stand by a village |

## Special names in a palette

- Any name under `mix` in `structures.json`: one of those blocks is picked for each spot (`keep` leaves what is there).
- `chest`: filled from the entry's `loot` (an empty chest if it has none).
- `arrow_dispenser`: a dispenser loaded with a few arrows. Put a `tripwire_hook_off` on it to make a trap.
- `tripwire`: `facing` `front`/`back` runs it front to back, `left`/`right` across.
- `jungle_puzzle`: works the jungle temple's lever puzzle. It expects its three levers one block in front of it and
  one above, and the torch that holds the piston two above and five in front.
