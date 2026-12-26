# Kodometer

A small speedometer for World of Warcraft: Forever.

- **Four units:** % speed, yards per second, yards per minute (the default) and yards per hour. Left-click the readout to change unit.
- **Five looks.** Shift-click the readout to change look:
  - *Slim*: just the number.
  - *Dial*: a needle gauge from 0% to 250%. Past that, the needle trembles against its peg.
  - *Trail*: a kodo trots along, leaving hoofprints that pass at your pace.
  - *Drums*: rolling digits, like an old car's odometer.
  - *Storyteller*: your speed, in words.
- **Plainsrunning bar** for tauren: fills over the buff's 30 stacks (+2% each) and turns gold at +60%. The Dial's needle and the Trail's hoofprints turn gold with it.
- **Hides in combat** by default. Titan Panel keeps showing your speed. Untick *Hide in combat* in the right-click menu to change that.
- **Records** per character, in the tooltip: top speed on foot, top speed mounted, and distance travelled. Flight paths and vehicles don't count.
- **Titan Panel:** also available there as a plugin named Kodometer. Other LibDataBroker displays work too.

Right-click for options, including size and background, or use `/kodo` with `percent`, `second`, `minute`, `hour`, `slim`, `dial`, `trail`, `drums`, `story`, `show`, `hide`, `combat`, `lock`, `bar` or `reset`.

## Install

Download `Kodometer-<version>-forever.zip` from [Releases](https://github.com/NatAvo/Kodometer/releases) and extract the `Kodometer` folder into `World of Warcraft\_forever_\Interface\AddOns`. In Satchel, use **Add from GitHub** with `NatAvo/Kodometer`. Restart the game afterwards.

This is an early version, tested so far only outside the game. If something looks wrong, please open an issue.

## When the game hides your speed

Forever can hide your own speed from addons, for example in combat. Addons may then display the value but not do arithmetic on it. While that lasts, the readout turns grey and shows yards per second, which is the unit the game supplies; Titan shows `--`; and distance and top speeds aren't recorded. If your buffs are hidden, the bar dims and keeps its last value.

## Development

`Kodometer/` is the addon. To add a look, add an entry to `Styles.lua`; the top of the file says what it needs. Run the tests with `python -m pytest tests` (needs `pytest` and `lupa`). `tests/stub.lua` is a guess at the client, so a pass doesn't prove it works in game.

Plainsrunning's buff is spell 1299038. Spell 1259918 is the passive racial that applies it.

To release, raise `## Version` in the TOC, commit, push, and run `python tools/make_release.py`.
