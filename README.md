# Glorp OS 2.7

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

## Glorper · Pickup 01

1. Open **Glorper**, press **C** and enter the computer ID shown at the staffed desk. Both computers need a modem with a working Rednet path. This is separate from the HTTPS updater.
2. Choose **1–7** to review a single free lot. Press **Y** to request it or **N** to go back. Stock is the physical count. Free lots exclude queued requests and partial stacks.
3. Check the order number and state. The screen refreshes about every 12 seconds. Use **R** to check immediately. If a request times out, refresh before trying again.
4. When the order is **Ready**, collect it with staff at Pickup 01. **Done** means the chest emptied. The system cannot verify who collected the items.

The desk accepts up to eight active requests with one per computer. Device IDs and Rednet messages are unverified. The desk requires a separate operator package, local approval and physical access controls. No funds are charged. Press **L** to use the original local shopping list. Lists, order status and notes are visible to anyone using that computer.

## Warehouse display

Connect an advanced monitor and a modem to a dedicated desktop. From the shell, use `glorp display ID` with the warehouse computer number. This read-only view uses stock and aggregate order counts. No staff enrollment is required. The monitor tabs and keys 1–3 select overview, inventory and trends. Use [ and ] to change stock pages. Ten minutes of chart data accumulate locally while the screen runs. Q closes the display. Run `glorp display off` to disable reopening on the next Glorp home launch. Existing custom startup files are left alone.

## Updates

Run glorp display ID on a dedicated office computer for a live Glorper wall. Touch the tabs to browse stock, track collections and watch ten minutes of sampled trends. Use glorp display off to disable display startup.

**Already on 2.3 or newer?** Press **U** on the home screen. **V** shows the running OS and the base loader separately. A 2.3 base can run 2.7 without a data pack replacement. The clock shows Minecraft time. Update history uses UTC and starts with the first run of version 2.4 or later.

A running 2.2 hub can import [glorp.release](https://raw.githubusercontent.com/Kerrryu/glorp-os/main/glorp.release) with **U**. Clients need to reach that hub once. Refresh the server data pack too so new computers start with HTTPS.

The launcher checks shortly after opening and approximately every five minutes while idle. The server must permit HTTPS to `raw.githubusercontent.com`. An explicit local source override takes priority. A device set to Rednet can switch back with `glorp source cloud` after upgrade and operator authentication.

Public apps ship together in one signed release. The loader verifies the RSA signature and version before activating a new copy. `glorp rescue` opens the bundled copy for one session. This repository contains only public distribution files.
