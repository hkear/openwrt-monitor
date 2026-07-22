include $(TOPDIR)/rules.mk

PKG_NAME:=monitor-tool
PKG_VERSION:=1.0.0
PKG_RELEASE:=1

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk

define Package/monitor-tool
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=System monitor with RRD history
  DEPENDS:=+rrdtool1
  MAINTAINER:=ArcMe
endef

define Package/monitor-tool/description
  Lightweight system monitor. Collects temperature, memory, CPU, 
  and network traffic into RRD databases with LuCI web UI.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/monitor-tool/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/usr/sbin/monitor-collect $(1)/usr/sbin/
	
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/etc/config/monitor-tool $(1)/etc/config/
	
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/etc/init.d/monitor-tool $(1)/etc/init.d/
	
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DATA) ./luasrc/controller/monitor.lua $(1)/usr/lib/lua/luci/controller/
	
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/view/monitor
	$(INSTALL_DATA) ./luasrc/view/monitor/* $(1)/usr/lib/lua/luci/view/monitor/
endef

$(eval $(call BuildPackage,monitor-tool))
