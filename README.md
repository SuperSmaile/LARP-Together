# LARP-Together

Source code of "Osta | LARP-Together", a co-op mod for the game Osta. Version 1.3.4.

The mod is written in Lua for UE4SS 4.0 (Osta runs on Unreal Engine 5.5). Osta has a hidden
listen server inside, so the mod uses it: the host runs the world, guests send requests and the
host sends the state back. Messages go through the game's own network calls, so nothing extra
has to be installed for LAN or VPN play.

Ready to play builds are on Nexus Mods. If you just want to play, take the archive from there,
not this repo.

## What's synced

- other players shown as Miku, Teto or Neru (each player picks their own)
- items: picking up, dropping, crates with stuff inside, backpacks, item condition
- digging, buying, money, the shared bank account, auctions, the quest board
- cars, the passenger seat, travelling together or to different places
- doors, drawers, sleep (both players have to agree), hats, sounds by distance

## Folders

- `mod/LARPTogether/` - the mod itself. It goes to `Osta/Binaries/Win64/ue4ss/Mods/LARPTogether/`.
  `Scripts/main.lua` starts everything, `coop_main.lua` loads the other `coop_*.lua` files.
  `puppets/` has the player models, made in Blender and saved as Lua tables.
- `tools/blender/` - scripts that make the models in Blender.
- `tools/build_release.sh` - packs the archive that goes to Nexus.
- `ue/` - a small UE 5.5.4 project for the mod's own items (the headset hat). It gets cooked
  into `LogicMods/LARPTogetherAssets.pak`. The cooked pak and the .blend files are not here.

## Playing over Steam

Steam play uses a separate small program, LARPBridge. Its source and build steps are here:
https://github.com/SuperSmaile/LARPBridge

The mod only starts and stops it (`coop_steam.lua`). Without it the mod still works over an
IP address (LAN, Radmin VPN and so on).

## Found a bug?

Open an issue here: https://github.com/SuperSmaile/LARP-Together/issues/new/choose
Pick "Bug report" and attach the logs from both players if you can. The form says where they are.
Questions about installing or connecting go to Discussions. English or Russian, both are fine.

## Credits

The player models are based on CC BY 4.0 models from Sketchfab, see `CREDITS.md`.
UE4SS is a separate project with its own license and is not included here.
Osta belongs to ForgottenCup. This mod is unofficial and has no game files in it.
