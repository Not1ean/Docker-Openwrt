m = Map("uboost-router", translate("UBoost Settings"), 
    translate("Configure UBoost router settings and integration"))

-- Основные настройки
s = m:section(TypedSection, "uboost", "Basic Configuration")
s.anonymous = true

s:option(Flag, "enabled", translate("Enable UBoost Services"), 
    translate("Enable or disable all UBoost services"))

s:option(ListValue, "operation_mode", translate("Operation Mode"))
s:option().value("standalone", "Standalone")
s:option().value("managed", "Managed")
s:option().default = "standalone"

s:option(Value, "backend_url", translate("Backend API URL"),
    translate("URL for UBoost backend API"))
s:option().default = "https://api.ubst.space/router-api/v1"

s:option(Value, "auto_check_interval", translate("Status Check Interval"),
    translate("Interval in seconds for automatic status checks"))
s:option().datatype = "uinteger"
s:option().default = "3600"

-- Информация о устройстве
s = m:section(TypedSection, "uboost", "Device Information")
s.anonymous = true

router_id = s:option(Value, "user_id", translate("Router ID"))
router_id.readonly = true
router_id.description = translate("Unique identifier for this router")

registration_status = s:option(Value, "registration_status", translate("Registration Status"))
registration_status.readonly = true

user_email = s:option(Value, "user_email", translate("User Email"))
user_email.readonly = true

-- Статус сервисов
s = m:section(TypedSection, "status", "Service Status")
s.anonymous = true

s:option(Value, "internet_status", translate("Internet Status")):readonly()
s:option(Value, "vpn_status", translate("VPN Status")):readonly()
s:option(Value, "youtube_status", translate("YouTube Access Status")):readonly()
s:option(Value, "subscription_status", translate("Subscription Status")):readonly()

-- Кнопки управления
s = m:section(TypedSection, "uboost", "Manual Controls")
s.anonymous = true

check_btn = s:option(Button, "_check_status", translate("Check Status Now"))
check_btn.inputtitle = translate("Check Status")
check_btn.inputstyle = "apply"
function check_btn.write()
    luci.sys.call("/usr/libexec/uboost-api/status-check.sh --full >/dev/null 2>&1")
    luci.http.redirect(luci.dispatcher.build_url("admin/uboost/settings"))
end

restart_btn = s:option(Button, "_restart_services", translate("Restart Services"))
restart_btn.inputtitle = translate("Restart")
restart_btn.inputstyle = "apply"
function restart_btn.write()
    luci.sys.call("/etc/init.d/uboost-api restart >/dev/null 2>&1")
    luci.http.redirect(luci.dispatcher.build_url("admin/uboost/settings"))
end

return m
