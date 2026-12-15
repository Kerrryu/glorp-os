# Glorp OS 2.3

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
| U | Check for updates |
| Q | Exit to the shell |

Glorper saves a shopping list. Lists and notes are local to the device and visible to anyone using it. The public app does not place orders.

## Updates

Computers and pockets now check GitHub over HTTPS. Existing 2.2 devices can switch with one final hub update. A running 2.2 hub can import [glorp.release](https://raw.githubusercontent.com/Kerrryu/glorp-os/main/glorp.release) with **U**. Clients need to reach that hub once. Refresh the server data pack too so new computers start with HTTPS.

The launcher checks shortly after opening and approximately every five minutes while idle. The server must permit HTTPS to `raw.githubusercontent.com`. An explicit local source override takes priority. A device set to Rednet can switch back with `glorp source cloud` after upgrade and operator authentication.

Public apps ship together in one signed release. The loader verifies the RSA signature and version before activating a new copy. `glorp rescue` opens the bundled copy for one session. This repository contains only public distribution files.
