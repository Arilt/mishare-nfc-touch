#!/system/bin/sh
# Magisk 安装阶段执行
# 本模块只写运行时属性、sepolicy 与一个只能由 overlay 提供的 cust 特性文件，
# 不覆盖 /system /vendor /product 任何真实文件。

ui_print ""
ui_print "- MiShare NFC Touch Share Enabler"
ui_print "- 原理: 注入 ro.vendor.nfc.mitouch=1 + sepolicy 放行 + cust 特性 overlay"
ui_print "- 不修改 /system /vendor /product 任何真实文件"
ui_print "- 重启后生效"

# 目录与普通文件权限
set_perm_recursive "$MODPATH" 0 0 0755 0644 2>/dev/null || true
# Magisk 直接执行这些脚本，必须有可执行位（zip 解压常丢失）
for s in post-fs-data.sh service.sh uninstall.sh; do
    [ -f "$MODPATH/$s" ] && set_perm "$MODPATH/$s" 0 0 0755 2>/dev/null
done
