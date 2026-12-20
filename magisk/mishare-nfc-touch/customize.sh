#!/system/bin/sh
# Magisk 安装阶段执行
# 本模块只写运行时属性、不覆盖任何系统文件，无需 magic mount 文件。
# 这里仅做提示与安装后自检准备（真正的属性注入在 post-fs-data / service）。

ui_print ""
ui_print "- MiShare NFC Touch Share Enabler"
ui_print "- 原理: 注入 ro.vendor.nfc.mitouch=1，让 mi_connect_service 判定支持贴贴分享"
ui_print "- 不修改 /system /vendor /product 任何文件"
ui_print "- 重启后生效"

# 目录与普通文件权限
set_perm_recursive "$MODPATH" 0 0 0755 0644 2>/dev/null || true
# Magisk 直接执行这些脚本，必须有可执行位（zip 解压常丢失）
for s in post-fs-data.sh service.sh uninstall.sh; do
    [ -f "$MODPATH/$s" ] && set_perm "$MODPATH/$s" 0 0 0755 2>/dev/null
done
