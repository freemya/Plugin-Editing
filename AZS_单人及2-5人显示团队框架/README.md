# Solo + 2-5 player Raid5 layout patch

Changed files:
- Components/UnitFrames/Units/Raid5.lua
- Components/UnitFrames/Units/Party.lua

Intended behavior:
- Solo: show the Raid5 layout and bind its first slot to `player`.
- Normal 2-5 player party: use the Raid5 layout.
- Hide the ordinary Party layout for normal parties to prevent duplicate frames.
- Retain existing Raid5 raid-size rules and other Party module raid rules.

Install:
1. Exit the game completely.
2. Back up the original two files.
3. Download the two changed files from the links in the repository and copy them into the matching paths under Interface/AddOns/AzerothSurvivorsUI/.
4. Start the game again; do not rely on /rl to replace source files.

Runtime validation is still required on the target client, especially its secure unit-frame API. Test solo, 2-player, and 3-5 player groups out of combat.
