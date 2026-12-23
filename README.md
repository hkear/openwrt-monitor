# OpenWrt Monitor

[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-blue.svg)](LICENSE)


[English](README_en.md)

轻量级 OpenWrt LuCI 系统监控插件，基于 RRD 数据库记录历史数据并生成图表。

实时展示 CPU 温度、CPU/内存使用率、WAN/LAN 流量和运行时间，支持可配置的自动刷新和服务器端 `rrdtool graph` 历史曲线。

## 预览

![OpenWrt Monitor 预览](assets/preview.png)

## 功能

- **概览面板** — 实时指标卡片 + 详情表格，含 1 小时均值和状态标识
- **历史曲线** — `rrdtool graph` 生成 PNG 图表，覆盖 5 分钟到 30 天
- **可配置自动刷新** — 开关切换，可选 5/10/30/60 秒间隔
- **UCI 配置化** — 数据目录、WAN/LAN 接口名、采集间隔均可配
- **轻量无依赖** — 纯 Shell 采集器 + Lua LuCI 控制器，无需 Python/Ruby
- **跨平台** — 已验证 mediatek/filogic 和 rockchip/armv8（ARMv8, OpenWrt 24.10），设计目标为通用 ARM 平台

## 环境要求

- OpenWrt / ImmortalWrt 24.10+（ucode 驱动的 LuCI）
- `rrdtool1` 包（`opkg install rrdtool1`）
- `luci-base`（含 ucode 运行时）

## 快速安装

```sh
# 1. 安装 rrdtool
opkg update && opkg install rrdtool1

# 2. 部署文件
scp -r package/monitor-tool/files/* /
scp -r package/monitor-tool/luasrc/* /usr/lib/lua/luci/

# 3. 配置 UCI（编辑 /etc/config/monitor-tool）
uci set monitor-tool.core=monitor
uci set monitor-tool.core.db_dir='/tmp/monitor' # 重启会丢失；持久化请改到 /mnt/sdcard 等
uci set monitor-tool.core.wan_if='pppoe-wan'    # 按实际接口修改，常见还有 eth0/wan
uci set monitor-tool.core.lan_if='br-lan'
uci set monitor-tool.core.interval='60'
uci commit monitor-tool

# 4. 启动
/etc/init.d/monitor-tool enable
/etc/init.d/monitor-tool start

# 5. 访问
# LuCI → 状态 → 系统监控
# http://<路由器IP>/cgi-bin/luci/admin/status/monitor
```

## 文件结构

```
package/monitor-tool/
├── files/
│   ├── etc/
│   │   ├── config/monitor-tool      # UCI 默认配置
│   │   └── init.d/monitor-tool      # procd 启动脚本
│   └── usr/sbin/
│       ├── monitor-collect          # Shell 采集器（rrdtool update）
│       └── monitor-graphs.sh        # 静态 PNG 图表生成
└── luasrc/
    ├── controller/monitor.lua       # LuCI 路由 + 图表命令
    └── view/monitor/
        ├── overview.htm             # 概览面板（卡片 + 表格）
        └── history.htm              # 历史曲线（PNG 自动加载）
```

## UCI 配置项

| 配置项     | 默认值          | 说明                                |
|------------|----------------|-------------------------------------|
| `db_dir`   | `/tmp/monitor` | RRD 数据库目录（重启丢失，持久化请自行挂载到 /mnt/*） |
| `wan_if`   | `eth0`         | `/proc/net/dev` 中的 WAN 接口名（常见 pppoe-wan / eth0 / wan） |
| `lan_if`   | `br-lan`       | `/proc/net/dev` 中的 LAN 接口名     |
| `interval` | `60`           | 采集间隔（秒）                      |

## 架构

```
┌──────────────────┐     ┌──────────────────┐
│  monitor-collect │────▶│  RRD 文件 (.rrd)  │
│  (Shell, 类 cron │     │  /tmp/monitor/    │
│   循环采集)      │     └────────┬─────────┘
└────────┬─────────┘              │
         │                        ▼
         │              ┌──────────────────┐
         └─────────────▶│ monitor-graphs.sh │──▶ /www/monitor-graphs/*.png
                        └──────────────────┘
                                        │
┌──────────────────┐                    │
│  LuCI 概览页面   │◀── JSON ──┐       │
│  (AJAX 刷新)     │           │       │
└──────────────────┘     ┌─────┴──────┐
                          │ controller │
┌──────────────────┐     │ monitor.lua│
│  LuCI 历史曲线   │◀───│ (LuCI 调度) │
│  (PNG <img>)     │     └────────────┘
└──────────────────┘
```

## 跨平台适配说明

采集脚本通过 UCI 读取配置，自动适配不同设备：

| 差异点       | 处理方式                                      |
|-------------|----------------------------------------------|
| 数据目录     | UCI `db_dir`，默认 `/tmp/monitor`             |
| 网络接口     | UCI `wan_if` / `lan_if`，默认 `eth0`/`br-lan` |
| 温度传感器   | 统一读 `/sys/class/thermal/thermal_zone0/temp`（毫度自动 ÷1000） |
| CPU 统计     | 按 `/proc/stat` 字段位读取，不依赖 awk         |
| 内存统计     | 读 `/proc/meminfo` 的 `MemAvailable`          |
| 算术运算     | 全部整数 Shell 运算，无需 `bc`                  |
| rrdtool 图表 | `rrdtool1` 1.0.50 兼容，颜色用裸十六进制（无 `#`） |

## License

MIT

## License

This project is licensed under the [MIT + NO CLAUDE License (MITNC-1.0)](LICENSE).
