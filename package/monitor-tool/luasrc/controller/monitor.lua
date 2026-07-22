module("luci.controller.monitor", package.seeall)

function index()
    entry({"admin", "status", "monitor"}, alias("admin", "status", "monitor", "overview"), _("系统监控"), 60)
    entry({"admin", "status", "monitor", "overview"}, template("monitor/overview"), _("概览"), 1)
    entry({"admin", "status", "monitor", "history"}, template("monitor/history"), _("历史曲线"), 2)
    entry({"admin", "status", "monitor", "data"}, call("get_data")).leaf = true
    entry({"admin", "status", "monitor", "uptime"}, call("get_uptime")).leaf = true
end

local TMP_DIR = "/tmp/monitor-graphs"

-- 返回系统运行时间（秒）
function get_uptime()
    local http = require("luci.http")
    local f = io.open("/proc/uptime", "r")
    if not f then
        http.status(500, "Failed")
        return
    end
    local sec = tonumber(f:read("*n"))
    f:close()
    http.prepare_content("text/plain")
    http.write(tostring(math.floor(sec or 0)))
end

local metric_cfg = {
    temp   = {ds="temp", label="CPU Temperature", color="FF6600", min=0, max=100},
    cpu    = {ds="cpu",  label="CPU Usage",       color="2196F3", min=0, max=100},
    mem    = {ds="mem",  label="Memory Usage",     color="4CAF50", min=0, max=100},
    wan_rx = {ds="rx",   label="WAN Download",     color="FF9800", min=0, max="U"},
    wan_tx = {ds="tx",   label="WAN Upload",       color="9C27B0", min=0, max="U"},
    lan_rx = {ds="rx",   label="LAN Download",     color="607D8B", min=0, max="U"},
    lan_tx = {ds="tx",   label="LAN Upload",       color="795548", min=0, max="U"},
}

-- 保留天数（默认30天）
local RETENTION_DAYS = 30

-- 从 UCI 读取数据目录，兼容不同 ARM 平台
local uci = require("luci.model.uci").cursor()
local RRD_DIR = uci:get("monitor-tool", "core", "db_dir") or "/tmp/monitor"

-- 生成 RRD 图表的 PNG（返回静态路径，避免 uhttpd 大图 CGI 问题）
local STATIC_GRAPH_DIR = "/www/monitor-graphs"
function get_graph()
    local http = require("luci.http")
    local metric = http.formvalue("metric") or "temp"
    local range = http.formvalue("range") or "1h"

    local rrd_file = RRD_DIR .. "/" .. metric .. ".rrd"
    local f = io.open(rrd_file, "r")
    if not f then http.status(404, "No data"); return end
    f:close()

    local cfg = metric_cfg[metric] or {ds="val", label=metric, color="333333", min=0, max="U"}
    local now = os.time()
    local start, end_t = now - 3600, now

    if range == "5m" then start = now - 300
    elseif range == "10m" then start = now - 600
    elseif range == "30m" then start = now - 1800
    elseif range == "1h" then start = now - 3600
    elseif range == "6h" then start = now - 21600
    elseif range == "24h" then start = now - 86400
    elseif range == "7d" then start = now - 604800
    elseif range == "30d" then start = now - 2592000
    else start = now - 3600
    end

    -- 静态文件路径
    os.execute("mkdir -p " .. STATIC_GRAPH_DIR)
    local png = STATIC_GRAPH_DIR .. "/" .. metric .. "_" .. range .. ".png"

    -- rrdtool 1.0.50 graph 命令 (no --rigid for auto-scale metrics)
    local opts = string.format(
        "rrdtool graph %s --start %d --end %d --width 800 --height 300 --imgformat PNG "
        .. "--lower-limit %s ",
        png, start, end_t, tostring(cfg.min)
    )
    if cfg.max ~= "U" then
        opts = opts .. string.format("--upper-limit %s --rigid ", tostring(cfg.max))
    end
    local cmd = opts
        .. string.format("DEF:v=%s:%s:AVERAGE ", rrd_file, cfg.ds)
        .. string.format("'AREA:v#%s40' ", cfg.color)
        .. string.format("'LINE1:v#%s:%s' ", cfg.color, cfg.label)
        .. "2>/dev/null"

    local rc = os.execute(cmd)
    if rc ~= 0 then
        http.status(500, "Graph failed")
        return
    end

    http.prepare_content("text/plain")
    http.write("OK")
end

-- JSON API for overview page
function get_data()
    local http = require("luci.http")
    local jsonc = require("luci.jsonc")
    local metric = http.formvalue("metric") or "temp"

    local rrd_file = RRD_DIR .. "/" .. metric .. ".rrd"
    local f = io.open(rrd_file, "r")
    if not f then
        http.prepare_content("application/json")
        http.write(jsonc.stringify({error = "no data"}))
        return
    end
    f:close()

    local now = os.time()
    -- 最近5分钟的数据
    local cmd = string.format(
        "rrdtool fetch %s AVERAGE --resolution 60 --start %d --end %d 2>/dev/null",
        rrd_file, now - 600, now
    )
    local handle = io.popen(cmd)
    local result = handle:read("*a")
    handle:close()

    local values = {}
    for line in result:gmatch("([^\n]+)") do
        local ts_str, val_str = line:match("^(%d+):%s*([%d%.%+%-eE]+)")
        if ts_str and val_str and val_str ~= "nan" then
            values[#values+1] = tonumber(val_str)
        end
    end

    local latest = values[#values]
    local avg = 0
    if #values > 0 then
        for _, v in ipairs(values) do avg = avg + v end
        avg = avg / #values
    end

    http.prepare_content("application/json")
    http.write(jsonc.stringify({
        latest = latest or -1,
        avg = avg or -1,
        count = #values
    }))
end

-- 历史曲线页面用
function get_history_json()
    local http = require("luci.http")
    local jsonc = require("luci.jsonc")
    local metric = http.formvalue("metric") or "temp"
    local range = http.formvalue("range") or "1h"

    local rrd_file = RRD_DIR .. "/" .. metric .. ".rrd"
    local f = io.open(rrd_file, "r")
    if not f then
        http.prepare_content("application/json")
        http.write(jsonc.stringify({error = "no data"}))
        return
    end
    f:close()

    local now = os.time()
    local start, res = now - 3600, 60
    if range == "5m" then start, res = now-300, 60
    elseif range == "10m" then start, res = now-600, 60
    elseif range == "30m" then start, res = now-1800, 60
    elseif range == "1h" then start, res = now-3600, 60
    elseif range == "6h" then start, res = now-21600, 300
    elseif range == "24h" then start, res = now-86400, 300
    elseif range == "7d" then start, res = now-604800, 1800
    elseif range == "30d" then start, res = now-2592000, 7200
    end

    local cmd = string.format(
        "rrdtool fetch %s AVERAGE --resolution %d --start %d --end %d 2>/dev/null",
        rrd_file, res, start, now
    )
    local handle = io.popen(cmd)
    local result = handle:read("*a")
    handle:close()

    local data = {}
    for line in result:gmatch("([^\n]+)") do
        local ts_str, val_str = line:match("^(%d+):%s*([%d%.%+%-eE]+)")
        if ts_str and val_str and val_str ~= "nan" then
            data[#data+1] = {tonumber(ts_str), tonumber(val_str)}
        end
    end

    http.prepare_content("application/json")
    http.write(jsonc.stringify({metric=metric, data=data, points=#data}))
end
