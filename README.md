# Level Talents

Spends new talent points in a set order as you level on WoW Forever. It runs out of combat only and stays off until you enable it on a character. Shaman, Druid, Hunter, Protection Warrior and Combat Rogue are set up so far.

## Commands

| Command | What it does |
| --- | --- |
| `/ltal show` | Opens or closes the build window on its own, without the talent window |
| `/ltal on` | Enables this character and spends any available points |
| `/ltal off` | Disables this character |
| `/ltal status` | Shows whether this character is on and which build applies |
| `/ltal check` | Lists every difference between this character's talents and the build, without changing anything |
| `/ltal preview` | Lists what would be learned without changing anything |
| `/ltal run` | Tries again now |
| `/ltal backup` | Shows the talent string saved before the last change |

## Build window

The build window opens on the right of the game's talent window whenever the Talents tab is shown. It lists this character's build in two columns, one row per talent rank: the guide's level, the icon and talent, the rank, and a status. Done means learned, New means learned this session, Due means an unspent point covers it, and Next is the next rank to come. It compares the build with your primary spec and updates as points are spent. If something is stopping the addon, the reason appears at the top. Hover over a row for the talent's full name and tooltip.

`/ltal show` also opens it on its own, without the talent window. You can drag it there, and if you leave it open it reopens at your next login.

## Trainer spells

At your class trainer, spells your build uses are shown in green. Optional ones are orange and ones it doesn't need are grey, each with a short reason. When the trainer opens, a chat line gives the count and cost of each group. Classes without a list in `Spells.lua` aren't marked. It works on every character, whether the addon is on or not, and never trains or blocks anything. The lists are in `Spells.lua`, one per class. Each entry is `{ spell, from level, kind, reason }`, where from level `0` marks every rank and `32` marks only the ranks the trainer offers from level 32.

## When points are spent

The addon doesn't check your level. Whenever you have unspent talent points, it spends them on the next ranks in the order. That covers points that come early, such as from the legacy Talented rank. It checks when you level up, log in, or your talent points change.

## Adding builds

Add each class to `ns.Builds` in `Builds.lua`, keyed by class token such as `SHAMAN`. Each `order` step is `{ level, talent, ranks }`. The level comes from the build guide and is only shown in the window for reference. To block a character completely, add its full name to `ns.ProtectedCharacters`.

## Safety rules

- It only buys talents. It never refunds or swaps them.
- It follows the order strictly and stops at the first rank it can't buy.
- It stops if the character has talents outside the build, or more ranks than the build uses.
- It refuses to run if any talent in the build can't be found in the tree.
- It waits for combat to end and for the talent window to close.
- It leaves the second spec, unapplied talent changes and the Starter Build alone.
- It saves the last 10 builds per character before changing anything.
