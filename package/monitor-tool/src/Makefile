COLLECTOR_SRC = collector.c
COLLECTOR_OBJ = collector.o
TARGET = monitor-tool

# OpenWrt SDK 交叉编译
# 用法示例：make CC=/path/to/arm-openwrt-linux-gcc
CC ?= gcc
CFLAGS = -Os -Wall -Werror
LDFLAGS = -lrrd

all: $(TARGET)

$(COLLECTOR_OBJ): $(COLLECTOR_SRC)
	$(CC) $(CFLAGS) -c -o $@ $<

$(TARGET): $(COLLECTOR_OBJ)
	$(CC) $(CFLAGS) -o $@ $^ $(LDFLAGS)

clean:
	rm -f $(COLLECTOR_OBJ) $(TARGET)

install:
	install -d $(DESTDIR)/usr/sbin
	install -m 755 $(TARGET) $(DESTDIR)/usr/sbin/
