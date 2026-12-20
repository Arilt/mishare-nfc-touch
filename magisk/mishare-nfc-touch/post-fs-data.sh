#!/system/bin/sh
# MiShare NFC Touch Share Enabler
# post-fs-data 阶段：在 com.xiaomi.mi_connect_service 与 com.android.nfc 启动之前注入
# ro.vendor.nfc.mitouch=1。这一属性有「双层门控」：
#   1) mi_connect_service (system_app) 读它 → 决定「小米互传」页是否显示「贴贴分享」入口；
#   2) com.android.nfc 里的 libnfc_nci (is_mitouch_supported) 读它 → 决定碰一碰时
#      是否写入小米专有的 NDEF external-type 记录（否则退化为普通 URL → 浏览器 404）。
# 第 2 层能否读到，依赖同目录 sepolicy.rule 放行 nfc 域读取 vendor_default_prop。
# 只改运行时属性表，不修改 /system、/vendor、/product 任何分区文件。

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
# 用 resetprop -n 绕过 property service，才能新建 ro. 前缀属性。
# resetprop 会把该属性标记为 vendor_default_prop context（而非 property_contexts
# 中声明的 vendor_nfc_mi_prop），因此必须有 sepolicy.rule 放行，nfc 域才能读到。
# 幂等：读取受 SELinux 限制（shell 上下文读不到 ro.vendor.*），因此无条件写入。
$RP -n ro.vendor.nfc.mitouch 1 2>/dev/null
echo "mishare_nfc_touch: set ro.vendor.nfc.mitouch=1 (post-fs-data)" > /dev/kmsg 2>/dev/null

# sepolicy 放行（关键，双保险）：
# 标准 Magisk 会在早期自动加载模块根目录的 sepolicy.rule，但部分 fork
# （实测本机 0972f67d-alpha）不会加载，导致 nfc 域仍无权读 vendor_default_prop，
# 碰一碰退化为普通 NDEF URI（接收端浏览器打开 404）。
# 这里在 com.android.nfc 启动之前主动应用同一条规则，确保所有版本都生效。
# 与 sepolicy.rule 是同一条规则，重复 apply 幂等无害。
if command -v magiskpolicy >/dev/null 2>&1; then
    MP="magiskpolicy"
elif [ -x /data/adb/magisk/magiskpolicy ]; then
    MP="/data/adb/magisk/magiskpolicy"
elif [ -n "${MAGISKTMP:-}" ] && [ -x "$MAGISKTMP/magiskpolicy" ]; then
    MP="$MAGISKTMP/magiskpolicy"
else
    MP=""
fi
if [ -n "$MP" ]; then
    $MP --live "allow nfc vendor_default_prop file { read getattr map open }" 2>/dev/null
    echo "mishare_nfc_touch: applied sepolicy rule via $MP (post-fs-data)" > /dev/kmsg 2>/dev/null
else
    echo "mishare_nfc_touch: magiskpolicy not found, relying on sepolicy.rule" > /dev/kmsg 2>/dev/null
fi

exit 0
