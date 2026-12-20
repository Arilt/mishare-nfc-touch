#!/system/bin/sh
# Magisk 安装阶段执行
# 本模块只写运行时属性、不覆盖任何系统文件，无需 magic mount 文件。
# 这里仅做提示与安装后自检准备（真正的属性注入在 post-fs-data / service）。

ui_print ""
ui_print "- MiShare NFC Touch Share Enabler"
ui_print "- 原理: 注入 nfc_mitouch_version=1 恢复「贴贴分享」入口"
ui_print "- 不修改 /system /vendor /product 任何文件"
ui_print "- 重启后生效"

# 确保脚本可执行（某些刷入方式会丢失执行位）
set_perm_recursive "$MODPATH" 0 0 0755 0644 2>/dev/null || true
