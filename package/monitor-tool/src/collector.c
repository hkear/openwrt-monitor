#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <time.h>
#include <sys/stat.h>
#include <rrd.h>

/* 配置默认值 */
#define INTERVAL 60          /* 采集间隔（秒） */
#define DB_DIR "/tmp/monitor"              /* RRD 数据库目录，兼容所有 ARM 平台 */
#define MAX_IFNAME 16

static volatile int running = 1;

void sig_handler(int sig) {
    running = 0;
}

/* 确保目录存在 */
static void ensure_dir(const char *path) {
    struct stat st = {0};
    if (stat(path, &st) == -1) {
        mkdir(path, 0755);
    }
}

/* 读取 /proc/stat 获取 CPU 使用率 */
static long long get_cpu_usage(long long *prev_idle, long long *prev_total) {
    static long long prev_idle_val = 0, prev_total_val = 0;
    char buf[512];
    FILE *fp = fopen("/proc/stat", "r");
    if (!fp) return -1;
    
    if (!fgets(buf, sizeof(buf), fp)) { fclose(fp); return -1; }
    fclose(fp);
    
    long long user, nice, sys, idle, iowait, irq, softirq, steal;
    sscanf(buf, "cpu %lld %lld %lld %lld %lld %lld %lld %lld",
           &user, &nice, &sys, &idle, &iowait, &irq, &softirq, &steal);
    
    long long total = user + nice + sys + idle + iowait + irq + softirq + steal;
    long long diff_idle = idle - prev_idle_val;
    long long diff_total = total - prev_total_val;
    
    prev_idle_val = idle;
    prev_total_val = total;
    
    if (prev_idle) *prev_idle = diff_idle;
    if (prev_total) *prev_total = diff_total;
    
    return (diff_total > 0) ? (100 - diff_idle * 100 / diff_total) : 0;
}

/* 读取内存信息 */
static long get_mem_usage(void) {
    char buf[128];
    long total = 0, free = 0;
    FILE *fp = fopen("/proc/meminfo", "r");
    if (!fp) return -1;
    
    while (fgets(buf, sizeof(buf), fp)) {
        if (sscanf(buf, "MemTotal: %ld kB", &total) == 1) continue;
        if (sscanf(buf, "MemAvailable: %ld kB", &free) == 1) continue;
    }
    fclose(fp);
    
    if (total == 0) return -1;
    return (total - free) * 100 / total;
}

/* 读取温度 */
static int get_temp(void) {
    FILE *fp = fopen("/sys/class/thermal/thermal_zone0/temp", "r");
    if (!fp) return -1;
    int temp;
    if (fscanf(fp, "%d", &temp) != 1) { fclose(fp); return -1; }
    fclose(fp);
    return temp / 1000;  /* 转为摄氏度 */
}

/* 读取流量 */
static long long get_net_bytes(const char *ifname, int rx) {
    char buf[256];
    FILE *fp = fopen("/proc/net/dev", "r");
    if (!fp) return -1;
    
    /* 跳过前两行标题 */
    fgets(buf, sizeof(buf), fp);
    fgets(buf, sizeof(buf), fp);
    
    while (fgets(buf, sizeof(buf), fp)) {
        char name[MAX_IFNAME];
        long long rx_bytes, tx_bytes;
        if (sscanf(buf, "%15[^:]: %lld %*d %*d %*d %*d %*d %*d %*d %lld",
                   name, &rx_bytes, &tx_bytes) == 3) {
            if (strcmp(name, ifname) == 0) {
                fclose(fp);
                return rx ? rx_bytes : tx_bytes;
            }
        }
    }
    fclose(fp);
    return -1;
}

/* 创建 RRD 数据库 */
static int create_rrd(const char *rrd_path, const char *ds_name, const char *ds_type) {
    struct stat st;
    if (stat(rrd_path, &st) == 0) return 0; /* 已存在 */
    
    const char *argv[] = {
        rrd_path,
        "--step", "60",
        "DS:val:GAUGE:120:0:U",
        "RRA:AVERAGE:0.5:1:1440",    /* 1分钟粒度, 24小时 */
        "RRA:AVERAGE:0.5:5:2016",    /* 5分钟粒度, 7天 */
        "RRA:AVERAGE:0.5:60:744",    /* 1小时粒度, 31天 */
        "RRA:AVERAGE:0.5:1440:365",  /* 1天粒度, 1年 */
        NULL
    };
    
    /* 替换 DS 名和类型 */
    char ds_def[64];
    snprintf(ds_def, sizeof(ds_def), "DS:%s:%s:120:0:U", ds_name, ds_type);
    
    /* 重新构建参数 */
    const char *rrd_argv[10];
    int i = 0;
    rrd_argv[i++] = "create";
    rrd_argv[i++] = argv[0];
    rrd_argv[i++] = argv[1];
    rrd_argv[i++] = ds_def;
    rrd_argv[i++] = argv[3];
    rrd_argv[i++] = argv[4];
    rrd_argv[i++] = argv[5];
    rrd_argv[i++] = argv[6];
    rrd_argv[i] = NULL;
    
    rrd_clear_error();
    int ret = rrd_create(i, (char **)rrd_argv);
    if (ret != 0) {
        fprintf(stderr, "rrd_create failed: %s\n", rrd_get_error());
        return -1;
    }
    return 0;
}

/* 更新 RRD */
static int update_rrd(const char *rrd_path, double val) {
    char update_cmd[512];
    time_t now = time(NULL);
    snprintf(update_cmd, sizeof(update_cmd), "%lld:%.2f", (long long)now, val);
    
    const char *argv[] = {"update", rrd_path, update_cmd, NULL};
    rrd_clear_error();
    int ret = rrd_update(2, (char **)argv);
    if (ret != 0) {
        fprintf(stderr, "rrd_update failed: %s\n", rrd_get_error());
        return -1;
    }
    return 0;
}

int main(int argc, char **argv) {
    signal(SIGTERM, sig_handler);
    signal(SIGINT, sig_handler);
    
    ensure_dir(DB_DIR);
    
    /* 创建各指标 RRD */
    create_rrd(DB_DIR "/temp.rrd", "temp", "GAUGE");
    create_rrd(DB_DIR "/cpu.rrd", "cpu", "GAUGE");
    create_rrd(DB_DIR "/mem.rrd", "mem", "GAUGE");
    create_rrd(DB_DIR "/lan_rx.rrd", "rx", "COUNTER");
    create_rrd(DB_DIR "/lan_tx.rrd", "tx", "COUNTER");
    create_rrd(DB_DIR "/wan_rx.rrd", "rx", "COUNTER");
    create_rrd(DB_DIR "/wan_tx.rrd", "tx", "COUNTER");
    
    /* 检测活跃网口；可通过环境变量覆盖以适配不同 ARM 平台 */
    const char *wan_if = getenv("MONITOR_WAN_IF") ? getenv("MONITOR_WAN_IF") : "eth0";
    const char *lan_if = getenv("MONITOR_LAN_IF") ? getenv("MONITOR_LAN_IF") : "br-lan";
    
    fprintf(stderr, "monitor-tool started (interval=%ds, db=%s)\n", INTERVAL, DB_DIR);
    
    long long prev_idle = 0, prev_total = 0;
    
    while (running) {
        /* 采集数据 */
        long cpu_pct = get_cpu_usage(&prev_idle, &prev_total);
        long mem_pct = get_mem_usage();
        int temp = get_temp();
        long long wan_rx = get_net_bytes(wan_if, 1);
        long long wan_tx = get_net_bytes(wan_if, 0);
        long long lan_rx = get_net_bytes(lan_if, 1);
        long long lan_tx = get_net_bytes(lan_if, 0);
        
        /* 写入 RRD */
        if (cpu_pct >= 0) update_rrd(DB_DIR "/cpu.rrd", cpu_pct);
        if (mem_pct >= 0) update_rrd(DB_DIR "/mem.rrd", mem_pct);
        if (temp >= 0) update_rrd(DB_DIR "/temp.rrd", temp);
        if (wan_rx >= 0) update_rrd(DB_DIR "/wan_rx.rrd", wan_rx);
        if (wan_tx >= 0) update_rrd(DB_DIR "/wan_tx.rrd", wan_tx);
        if (lan_rx >= 0) update_rrd(DB_DIR "/lan_rx.rrd", lan_rx);
        if (lan_tx >= 0) update_rrd(DB_DIR "/lan_tx.rrd", lan_tx);
        
        /* 等待 */
        for (int i = 0; i < INTERVAL && running; i++) {
            sleep(1);
        }
    }
    
    fprintf(stderr, "monitor-tool stopped\n");
    return 0;
}
