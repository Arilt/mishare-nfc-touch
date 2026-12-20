#!/system/bin/sh
# MiShare NFC Touch Share Enabler
# post-fs-data 阶段：在 com.xiaomi.mi_connect_service 等系统服务启动之前注入
# ro.vendor.nfc.mitouch=1，让 mi_connect_service 的 lyra-NfcHelper 判定
# 「MiNfcAdapter init suc / submitNfcInit ret:0」，从而在「小米互传」设置页显示
# 「贴贴分享」入口。只改运行时属性表，不修改 /system、/vendor、/product 任何分区文件。

MODDIR=${0%/*}

# resetprop 由 Magisk 提供（post-fs-data 阶段已在 PATH 中）
if command -v resetprop >/dev/null 2>&1; then
    RP="resetprop"
elif [ -x /product/bin/resetprop ]; then
    RP="/product/bin/resetprop"
elif [ -x /system/bin/resetprop ]; then
    RP="/system/bin/resetprop"
else
    echo "mishare_nfc_touch: resetprop not found, abort" > /dev/kmsg 2>/dev/null
    exit 1
fi

# 决定性门控：ro.vendor.nfc.mitouch
# 经归因验证（alioth / HyperOS 4.0）：这是 mi_connect_service 判定 tap-share 支持的
# 唯一必需属性。用 resetprop -n 绕过 property service，才能新建 ro. 前缀属性。
# 幂等：读取受 SELinux 限制（shell 上下文读不到 ro.vendor.*），因此无条件写入。
$RP -n ro.vendor.nfc.mitouch 1 2>/dev/null
echo "mishare_nfc_touch: set ro.vendor.nfc.mitouch=1 (post-fs-data)" > /dev/kmsg 2>/dev/null

exit 0
