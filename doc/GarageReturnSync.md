# Garage return sync watcher

The car can record dashcam clips or the box can copy them to the archive, but not at the same time. An archive copy temporarily unplugs the emulated USB drive, copies footage, then plugs it back in.

`archiveloop` starts a copy only after `archive-is-reachable.sh` can reach the configured archive server. It has no hook for when the car parks. After a drive, the Wi‑Fi chip on the box often fails to rejoin the saved network, so the reachability check never succeeds and the car may go to sleep before a copy starts. A full reboot usually rejoins Wi‑Fi. That gap is what this watcher addresses.

## How it works

A companion service, `teslausb-garage-watch.service`, runs `/root/bin/garage-return-watch.sh`. Setup from this branch installs both the script and the unit file under `/lib/systemd/system/`.

The watcher polls `archiveloop` log markers and environment (including the saved Wi‑Fi SSID and archive server from the running `archiveloop` process). It does not start its own `rclone` job and does not stop a copy. Only `archiveloop` ends a copy when the archive stops being reachable.

When `archiveloop` is in the “waiting for archive to be reachable” state, the car is in park, and the box is not on the saved Wi‑Fi:

1. It starts the same five-minute keep-awake cycle already used elsewhere (`awake_start`), without changing that script’s nudge command.
2. It nudges Wi‑Fi back with `wpa_cli` reconnect/reassociate, and periodically reloads the wireless module if the saved network stays down.
3. When reachability checks succeed, it creates `/tmp/archive_is_reachable` once so the existing `archiveloop` wait loop can proceed—no second copy process.

Park is detected over Bluetooth with `tesla-control` reading drive state; only whether the shift state includes park (`P`) matters. Do not log or print the rest of that response.

While an archive copy is running, the copy’s own `awake_start` hold keeps the car awake until the copy finishes or `archiveloop` stops it because the archive is no longer reachable (two failed reachability checks about a minute apart). The watcher stops only its extra keep-awake process, not the one owned by the copy. If the saved Wi‑Fi still has not returned after ten minutes, the watcher releases the car so it is not held awake all night.

## Requirements

- Bluetooth wake (`TESLA_BLE_VIN` and paired keys) or another configured keep-awake path used by `awake_start`, so the car can be nudged while waiting for Wi‑Fi.
- A non-`none` archive setup, so `archiveloop` waits until the archive server is reachable.