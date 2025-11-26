include $(TOPDIR)/rules.mk

PKG_NAME:=uboost-integration
PKG_VERSION:=1.0
PKG_RELEASE:=1

PKG_MAINTAINER:=Uboost Team <dev@uboost.com>
PKG_LICENSE:=MIT

include $(INCLUDE_DIR)/package.mk

define Package/uboost-integration
  SECTION:=utils
  CATEGORY:=Uboost
  TITLE:=UBoost Services Integration
  DEPENDS:=+kmod-amneziawg +amneziawg-tools +curl +ca-bundle
  PKGARCH:=all
endef

define Package/uboost-integration/description
  Integration package for UBoost DPI and VPN services
endef

define Build/Compile
	true
endef

define Package/uboost-integration/install
	# Конфигурация
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/etc/config/uboost-integration $(1)/etc/config/
	
	# Init скрипт (ДОБАВЛЕНО из нерабочей версии)
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/etc/init.d/uboost-integration $(1)/etc/init.d/
	
	# UCI defaults для инициализации
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/etc/uci-defaults/99-uboost-integration $(1)/etc/uci-defaults/
	
	# Скрипты управления
	$(INSTALL_DIR) $(1)/usr/libexec/uboost-api
	$(INSTALL_BIN) ./files/usr/libexec/uboost-api/dpi-manager.sh $(1)/usr/libexec/uboost-api/
	$(INSTALL_BIN) ./files/usr/libexec/uboost-api/payment-checker.sh $(1)/usr/libexec/uboost-api/
endef

# ДОБАВЛЕНО postinst из нерабочей версии
define Package/uboost-integration/postinst
#!/bin/sh
if [ -z "$$IPKG_INSTROOT" ]; then
	# Выполняем инициализацию при установке
	/etc/uci-defaults/99-uboost-integration
	
	# Включаем сервис
	/etc/init.d/uboost-integration enable
	/etc/init.d/uboost-integration start
	
	echo "UBoost Integration services installed successfully!"
fi
exit 0
endef

# ДОБАВЛЕНО prerm из нерабочей версии
define Package/uboost-integration/prerm
#!/bin/sh
if [ -z "$$IPKG_INSTROOT" ]; then
	# Останавливаем сервис перед удалением
	/etc/init.d/uboost-integration stop
	/etc/init.d/uboost-integration disable
fi
exit 0
endef

$(eval $(call BuildPackage,uboost-integration))
