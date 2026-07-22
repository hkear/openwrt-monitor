#!/bin/sh
# OpenWrt Monitor — regenerate static graph PNGs
# Called by monitor-collect after each data collection cycle

DB_DIR=$(uci -q get monitor-tool.core.db_dir || echo "/tmp/monitor")
OUT_DIR="/www/monitor-graphs"
NOW=$(date +%s)
mkdir -p "$OUT_DIR"

# CPU temp, CPU usage, memory — fixed scale 0-100
for metric in temp cpu mem; do
    case "$metric" in
        temp) min=0; max=100; color=FF6600; label="CPU Temperature" ;;
        cpu)  min=0; max=100; color=2196F3; label="CPU Usage" ;;
        mem)  min=0; max=100; color=4CAF50; label="Memory Usage" ;;
    esac
    for range in 5m 10m 30m 1h 6h 24h 7d 30d; do
        case "$range" in
            5m)   start=$((NOW-300)) ;;
            10m)  start=$((NOW-600)) ;;
            30m)  start=$((NOW-1800)) ;;
            1h)   start=$((NOW-3600)) ;;
            6h)   start=$((NOW-21600)) ;;
            24h)  start=$((NOW-86400)) ;;
            7d)   start=$((NOW-604800)) ;;
            30d)  start=$((NOW-2592000)) ;;
        esac
        rrdtool graph "$OUT_DIR/${metric}_${range}.png" \
            --start $start --end $NOW \
            --width 800 --height 300 --imgformat PNG \
            --lower-limit $min --upper-limit $max --rigid \
            "DEF:v=$DB_DIR/$metric.rrd:$metric:AVERAGE" \
            "AREA:v#${color}40" "LINE1:v#${color}:$label" 2>/dev/null
    done
done

# WAN/LAN traffic — auto-scale, no rigid
for metric in wan_rx wan_tx lan_rx lan_tx; do
    case "$metric" in
        wan_rx) color=FF9800; label="WAN Download" ;;
        wan_tx) color=9C27B0; label="WAN Upload" ;;
        lan_rx) color=607D8B; label="LAN Download" ;;
        lan_tx) color=795548; label="LAN Upload" ;;
    esac
    ds=$(echo "$metric" | sed 's/.*_//')  # rx or tx
    for range in 5m 10m 30m 1h 6h 24h 7d 30d; do
        case "$range" in
            5m)   start=$((NOW-300)) ;;
            10m)  start=$((NOW-600)) ;;
            30m)  start=$((NOW-1800)) ;;
            1h)   start=$((NOW-3600)) ;;
            6h)   start=$((NOW-21600)) ;;
            24h)  start=$((NOW-86400)) ;;
            7d)   start=$((NOW-604800)) ;;
            30d)  start=$((NOW-2592000)) ;;
        esac
        rrdtool graph "$OUT_DIR/${metric}_${range}.png" \
            --start $start --end $NOW \
            --width 800 --height 300 --imgformat PNG \
            --lower-limit 0 \
            "DEF:v=$DB_DIR/$metric.rrd:$ds:AVERAGE" \
            "AREA:v#${color}40" "LINE1:v#${color}:$label" 2>/dev/null
    done
done

logger -t monitor-graphs "static graphs updated"
