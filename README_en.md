# OpenWrt Monitor

[中文手册](README.md)

A lightweight OpenWrt LuCI plugin for real-time system monitoring with RRD-backed historical charts.

Shows CPU temperature, CPU/memory usage, WAN/LAN traffic, and uptime — with configurable auto-refresh and historical graphs generated server-side via `rrdtool graph`.

## Preview

![OpenWrt Monitor Preview](assets/preview.png)

## Features

- **Dashboard** — real-time cards + detail table with 1-hour averages and status indicators
- **Historical charts** — `rrdtool graph` PNGs for temp, CPU, memory, WAN/LAN traffic (5m to 30d)
- **Configurable auto-refresh** — toggle on/off, select 5s/10s/30s/60s interval
- **UCI-configurable** — data directory, WAN/LAN interface names, collection interval
- **Lightweight** — pure shell collector + Lua LuCI controller, no Python/Ruby deps
- **Cross-platform** — tested on mediatek/filogic and rockchip/armv8 (ARMv8, OpenWrt 24.10); designed for generic ARM OpenWrt targets

## Requirements

- OpenWrt / ImmortalWrt 24.10+ (ucode-based LuCI)
- `rrdtool1` package (`opkg install rrdtool1`)
- `luci-base` with ucode runtime

## Quick Install

```sh
# 1. Install rrdtool
opkg update && opkg install rrdtool1

# 2. Deploy files
scp -r package/monitor-tool/files/* /
scp -r package/monitor-tool/luasrc/* /usr/lib/lua/luci/

# 3. Configure UCI (edit /etc/config/monitor-tool)
uci set monitor-tool.core=monitor
uci set monitor-tool.core.db_dir='/tmp/monitor' # data is lost on reboot; use /mnt/sdcard for persistence
uci set monitor-tool.core.wan_if='pppoe-wan'    # adjust to your interface (common: pppoe-wan / eth0 / wan)
uci set monitor-tool.core.lan_if='br-lan'
uci set monitor-tool.core.interval='60'
uci commit monitor-tool

# 4. Start
/etc/init.d/monitor-tool enable
/etc/init.d/monitor-tool start

# 5. Access
# LuCI → Status → System Monitor (系统监控)
# http://<router>/cgi-bin/luci/admin/status/monitor
```

## Files

```
package/monitor-tool/
├── files/
│   ├── etc/
│   │   ├── config/monitor-tool      # UCI defaults
│   │   └── init.d/monitor-tool      # procd init script
│   └── usr/sbin/
│       ├── monitor-collect          # Shell collector (rrdtool update)
│       └── monitor-graphs.sh        # Static PNG generator
└── luasrc/
    ├── controller/monitor.lua       # LuCI routes + graph commands
    └── view/monitor/
        ├── overview.htm             # Dashboard with cards + table
        └── history.htm              # Chart selector with auto-loading PNGs
```

## UCI Configuration

| Option     | Default     | Description                        |
|------------|-------------|------------------------------------|
| `db_dir`   | `/tmp/monitor` | RRD database directory (lost on reboot; mount under /mnt/* for persistence) |
| `wan_if`   | `eth0`      | WAN interface name in `/proc/net/dev` (common: pppoe-wan / eth0 / wan) |
| `lan_if`   | `br-lan`    | LAN interface name                |
| `interval` | `60`        | Collection interval in seconds    |

## Architecture

```
┌──────────────────┐     ┌──────────────────┐
│  monitor-collect │────▶│  RRD files (.rrd) │
│  (shell, cron-   │     │  /tmp/monitor/    │
│   like loop)     │     └────────┬─────────┘
└────────┬─────────┘              │
         │                        ▼
         │              ┌──────────────────┐
         └─────────────▶│ monitor-graphs.sh │──▶ /www/monitor-graphs/*.png
                        └──────────────────┘
                                        │
┌──────────────────┐                    │
│  LuCI overview   │◀── JSON ──┐       │
│  (AJAX refresh)  │           │       │
└──────────────────┘     ┌─────┴──────┐
                          │ controller │
┌──────────────────┐     │ monitor.lua│
│  LuCI history    │◀───│ (LuCI disp) │
│  (PNG <img>)     │     └────────────┘
└──────────────────┘
```

## License

MIT
