#!/system/bin/sh
# MiShare NFC Touch Share Enabler
# post-fs-data 阶段：在任何系统服务启动之前注入 nfc_mitouch_version=1。
# 这是 HyperOS「小米互传 → 贴贴分享」入口显示的唯一 feature 门控属性。
# 只改运行时属性表，不修改 /system、/vendor、/product 等任何分区文件。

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

# 幂等：已是目标值就不重复写
CUR="$($RP nfc_mitouch_version 2>/dev/null)"
if [ "$CUR" != "1" ]; then
    $RP nfc_mitouch_version 1 2>/dev/null
    echo "mishare_nfc_touch: set nfc_mitouch_version=1 (was '${CUR}')" > /dev/kmsg 2>/dev/null
fi

exit 0
