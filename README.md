# Pal Breeder

A breeding calculator **inside Palworld** that works with the Pals you really own, plus an item search for the Palpedia.

It runs only on your own PC. It changes nothing in your save or on the server, and nobody else needs to install it.

![The Breeding tab with a breeding tree and ten paths](docs/gallery/breeding-tree.png)

## What it does

**Breeding tab** (a new tab in the game's main menu)
- Pick a Pal, up to four passives and a gender, and it finds ways to breed it from your own Palbox, party and bases.
- Shows up to ten paths as a tree, with the box page and slot of each Pal, the number of eggs and a time estimate.
- Can include catching wild Pals and adding passives at the surgery table. With Surgery Table ticked, it picks your Pals with the best IVs and adds the passive at the table.
- Picks your best Pals: the passives you want, few unwanted ones, then the highest IVs.
- Sort the Pals by work skill, or search by name or number. Pals that are not in your Palpedia yet are dark.
- Right-click a Pal to open its Palpedia page.

| ![Point at a Pal to see where it is and what it has](docs/gallery/tree-tooltip.png) | ![Pick passives from a list](docs/gallery/passives-list.png) | ![Pals you have not caught yet are dark](docs/gallery/pal-tooltip.png) |
|---|---|---|
| Point at a Pal to see where it is and what it has | Pick passives from a list | Pals you have not caught yet are dark |

| ![The Breeding tab before you pick a Pal](docs/gallery/overview.png) | ![Sort the Pals by work skill](docs/gallery/sort-list.png) |
|---|---|
| The Breeding tab before you pick a Pal | Sort the Pals by work skill |

**Saved Paths**
- Save a path and come back to it. Steps you have finished are ticked off from what is in your box.
- Recalculate, edit, rename or delete it.

| ![What is left to do](docs/gallery/saved-paths.png) | ![Change a saved path](docs/gallery/edit-path.png) |
|---|---|
| What is left to do | Change a saved path |

**Palpedia**
- Type an item ("flame organ") in the search bar to see every Pal that drops it or makes it at the ranch. Ranch Pals get a farming icon.
- The drops on a Pal's page show how many you get and how likely, for example `1–3 (100%)`.

| ![Type part of an item's name](docs/gallery/item-search.png) | ![Every Pal that gives Flame Organ](docs/gallery/item-results.png) | ![Drops with amount and chance](docs/gallery/palpedia-drops.png) |
|---|---|---|
| Type part of an item's name | Every Pal that gives it, with an icon for ranch Pals | Drops with amount and chance |

## Install

You need the Steam version of Palworld on Windows and [UE4SS for Palworld](https://github.com/Okaetsu/RE-UE4SS/releases/tag/palworld-4.0.0), the mod loader. If you do not have it yet, install that first.

**Prefer not to set that up yourself?** Palworld Overseer, a mod manager that installs UE4SS and mods for you, is in the works. Its link will be here once it is out.

1. Close Palworld. Download `Pal-Breeder.zip` from this project's **Releases** page.
2. Unzip it and drag the `Pal` folder into your Palworld folder (in Steam: right-click Palworld > Manage > Browse local files).
3. Start Palworld, walk up to your Palbox and **hold G**. Every page is read once.
4. Open the menu and go to the **Breeding** tab.

| ![Hold G at the Palbox](docs/gallery/palbox-g-key.png) | ![The scan reads every page](docs/gallery/palbox-scan.png) |
|---|---|
| Hold G at the Palbox | The scan reads every page |

**Update:** the same again, and replace the files. Your recorded Pals and saved paths stay.

**Remove:** close the game and delete the folder `Pal\Binaries\Win64\ue4ss\Mods\PalBreeder`. Your recorded Pals and saved paths are in its `data` folder; keep a copy if you want them later.

## Good to know

- The "Palbox Scan" line needs the game to be in English. Item and Pal names in the Palpedia search are English too.
- Drops and ranch items are read from your game. The list of Pals for breeding is made for the game version of December 2026, so new Pals need a new version of the mod.
- **Never use mods on official servers.** Pocketpair forbids it and can ban you. Mods are at your own risk, so back up your save first ([mod guideline](https://guideline.palworldgame.com/palworld-mod-guideline)).
- Do not use the Steam Workshop version of UE4SS together with this one: two copies crash the game.
- Something wrong? Open an issue and add the lines with `[PalBreeder]` from `Pal\Binaries\Win64\ue4ss\UE4SS.log`.

## How it works

| Part | What it is |
|---|---|
| `pal-breeder/package/files/PalBreeder/Scripts/main.lua` | the scan, the Breeding tab, the Palpedia link |
| `.../Scripts/calculator.lua` | the calculator and Saved Paths pages |
| `.../Scripts/palpedia.lua` | item search and drop amounts |
| `.../Scripts/drops.lua` | reads drops and ranch items from the game's own tables, so they fit your game version |
| `.../Scripts/pairings.lua` | reads which Pals make which Pal from the game's own tables, each time the game starts |
| `.../breeding/pals.txt` | Pals, passives and work skills |
| `palcalc-helper/` | a small program without a window that runs PalCalc's solver; the mod starts it and reads its answer from a file |
| `pal-breeder/build.ps1` | makes the zip for players |

The Pals you own are kept in `ue4ss/Mods/PalBreeder/data`, one file per world. Nothing is sent anywhere.

## Build and test

```powershell
# tests: the mod runs against a pretend game (Node.js)
cd pal-breeder
npm install
npm test

# release zip (needs the .NET 9 SDK)
powershell -ExecutionPolicy Bypass -File build.ps1
```

After a game update, make the list of Pals again with `palcalc-helper/make-pals.js`; it says at the top how it is used. Drops and breeding pairs need nothing: the mod reads them from the game.

## Made with AI

Most of the code and the texts were written by Claude (Anthropic). A human, the author, directed the design, decided what went in, and tested the mod in the real game.

## Thanks

Pal Breeder is inspired by and built on [PalCalc](https://github.com/tylercamp/palcalc) by Tyler Camp: its solver finds the paths. The mod loader is [UE4SS](https://github.com/Okaetsu/RE-UE4SS). Breeding pairs, drops and ranch items are read from your own game. See [THIRD-PARTY.md](THIRD-PARTY.md).

Made by Aadek. MIT licence: use it, change it, share it.
