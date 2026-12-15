# Glorp OS 2.4

A launcher and app catalog for CC: Tweaked computers and pockets. Glorp checks for signed public releases over HTTPS. Installed apps keep working when the update service is unreachable.

[Download the 26.1.2 data pack](https://raw.githubusercontent.com/Kerrryu/glorp-os/main/Glorp-OS-26.1.2.zip) · [Standalone Lua](https://raw.githubusercontent.com/Kerrryu/glorp-os/main/glorp.lua) · [Changes](changelog.json) · [Checksums](manifest.json)

## Get started

1. Back up your world and replace the old Glorp ZIP in the world's `datapacks` folder with the new ZIP. Keep a single copy active and restart the server.
2. Open a new computer or pocket. On an existing computer run `/rom/programs/glorp.lua` to bypass older root copies. The automatic launcher skips turtles, command computers and machines with custom root files.
3. Press **U** to check for an update. **Up to date** means this device received the same signed build it is running. Use **Q** to return to CraftOS, then `glorp version` to check the running and bundled versions.

For a single device without the data pack, download the standalone program to an unused path and run it from CraftOS.

```text
wget https://raw.githubusercontent.com/Kerrryu/glorp-os/main/glorp.lua glorp.lua
glorp
```

## On the launcher

| Key | Action |
| --- | --- |
| 1–4 | Open Glorper, Stacks, Notes or Help |
| / | Search by name or description |
| I | Switch between all and installed apps |
| S | Choose Sky, Forest or Night, rename this device or change check frequency |
| M | Manage apps, pin favorites or uninstall while keeping local data |
| P | Pin or unpin the selected app |
| D | Inspect the computer ID, label, storage and peripherals |
| V | See release notes, local activation history and the last update check |
| U | Check for updates now |
| Q | Exit to the shell |

Glorper saves a shopping list. Lists and notes are local to the device and visible to anyone using it. The public app does not place orders.

## Updates

Pin your favorite apps, switch themes, rename a device and check storage or peripherals. The new Update Center shows the latest check and local version history.

**Already on 2.3?** Press **U** on the home screen. **V** shows the running OS and the base loader separately. A 2.3 base can run 2.4 without a data pack replacement. The clock shows Minecraft time. Update history uses UTC and starts when the device first runs 2.4.

A running 2.2 hub can import [glorp.release](https://raw.githubusercontent.com/Kerrryu/glorp-os/main/glorp.release) with **U**. Clients need to reach that hub once. Refresh the server data pack too so new computers start with HTTPS.

The launcher checks shortly after opening and approximately every five minutes while idle. The server must permit HTTPS to `raw.githubusercontent.com`. An explicit local source override takes priority. A device set to Rednet can switch back with `glorp source cloud` after upgrade and operator authentication.

Public apps ship together in one signed release. The loader verifies the RSA signature and version before activating a new copy. `glorp rescue` opens the bundled copy for one session. This repository contains only public distribution files.
