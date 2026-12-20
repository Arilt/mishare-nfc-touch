#!/system/bin/sh
# 卸载阶段：清除模块注入的属性与设置，恢复出厂状态。
# 注意：uninstall.sh 在模块被移除时执行，此时 MODDIR 可能已变化，用固定路径。

# 删除决定性门控属性（ro. 属性删除同样需 -n 绕过 property service）
if command -v resetprop >/dev/null 2>&1; then
    resetprop -n -d ro.vendor.nfc.mitouch 2>/dev/null
elif [ -x /product/bin/resetprop ]; then
    /product/bin/resetprop -n -d ro.vendor.nfc.mitouch 2>/dev/null
fi

# 贴贴分享开关还原为默认关闭（首次安装时本模块置为 1）
settings delete system mishare_near_share 2>/dev/null

# 解除 cust 特性 overlay（v1.3.0）并清理状态目录；重启后彻底恢复原样
# 用 lazy umount：避免卸载瞬间打断正在读该目录的进程
umount -l /mi_ext/product 2>/dev/null
umount -l /data/adb/mishare_nfc_touch_state/lower 2>/dev/null
rm -rf /data/adb/mishare_nfc_touch_state 2>/dev/null

exit 0
