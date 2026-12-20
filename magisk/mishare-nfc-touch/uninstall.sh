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

exit 0
