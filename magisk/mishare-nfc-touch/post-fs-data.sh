#!/system/bin/sh
# MiShare NFC Touch Share Enabler
# post-fs-data 阶段：在 com.xiaomi.mi_connect_service 与 com.android.nfc 启动之前注入
# 门控，共三层：
#   1) ro.vendor.nfc.mitouch=1 → mi_connect_service (system_app) 显示「小米互传 → 贴贴分享」入口；
#   2) ro.vendor.nfc.mitouch=1 → com.android.nfc 内 libnfc_nci (is_mitouch_supported) 判定支持，
#      碰一碰时写入小米专有 NDEF 记录（否则退化为普通 URL → 浏览器 404）；
#      第 2 层能读到属性依赖 sepolicy 放行 nfc 域读取 vendor_default_prop；
#   3) cust 特性 mishare_support_tapshare=true（v1.3.0）→ 系统分享面板的「碰一碰」卡片/
#      提示窗与 MiShareConnectivity 的支持判定（HyperOSCustFeatureResolve 读
#      /mi_ext/product/etc/cust_features/device_features.xml）。
#      该文件在 alioth 的只读 /mi_ext/product 上不存在，且 /mi_ext/product 无法写入，
#      因此用 overlayfs 叠加一层只读视图注入，不修改任何系统分区。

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

# ---------- cust 特性 overlay（v1.3.0） ----------
# 目标：让 /mi_ext/product/etc/cust_features/device_features.xml 对 system_server 可见，
#       内容为 <bool name="mishare_support_tapshare">true</bool>。
# 要点：
#   a) /mi_ext/product 为只读挂载，用 overlayfs 合并：lowerdir 是 /mi_ext/product 的
#      bind 视图（保持原有 permissions / precust_theme / security 等全部内容），
#      upperdir 只新增 etc/cust_features/device_features.xml。
#   b) 状态目录放在 /data/adb/mishare_nfc_touch_state（不在模块目录内）：模块升级/重装
#      会清空模块目录，upperdir 若在模块目录会被删掉导致当前已挂载的 overlay 出错。
#   c) upperdir 默认 SELinux 标签为 adb_data_file，system_server 读该文件会被
#      avc denied { search }，HyperOSCustFeatureResolve 只能看到"文件不存在"。
#      必须把整个状态目录 chcon 为 u:object_r:system_file:s0。
#   d) 若 ROM 本身已提供该文件（原生支持机型），完全不介入。
CUST_XML="$MODDIR/cust_features/device_features.xml"
CUST_STATE=/data/adb/mishare_nfc_touch_state
CUST_TARGET=/mi_ext/product/etc/cust_features/device_features.xml
if [ -f "$CUST_XML" ] && [ -d /mi_ext/product/etc ]; then
    if [ -f "$CUST_TARGET" ]; then
        echo "mishare_nfc_touch: cust feature already present, skip overlay" > /dev/kmsg 2>/dev/null
    else
        mkdir -p "$CUST_STATE/upper/etc/cust_features" "$CUST_STATE/work" "$CUST_STATE/lower"
        cp -f "$CUST_XML" "$CUST_STATE/upper/etc/cust_features/device_features.xml"
        chmod 755 "$CUST_STATE" "$CUST_STATE/upper" "$CUST_STATE/upper/etc" \
            "$CUST_STATE/upper/etc/cust_features" "$CUST_STATE/work" "$CUST_STATE/lower"
        chmod 644 "$CUST_STATE/upper/etc/cust_features/device_features.xml"
        chcon -R u:object_r:system_file:s0 "$CUST_STATE" 2>/dev/null
        if mount --bind /mi_ext/product "$CUST_STATE/lower"; then
            if mount -t overlay overlay \
                -o "lowerdir=$CUST_STATE/lower,upperdir=$CUST_STATE/upper,workdir=$CUST_STATE/work" \
                /mi_ext/product; then
                echo "mishare_nfc_touch: cust feature overlay mounted (mishare_support_tapshare=true)" > /dev/kmsg 2>/dev/null
            else
                echo "mishare_nfc_touch: overlay mount failed" > /dev/kmsg 2>/dev/null
            fi
        else
            echo "mishare_nfc_touch: bind lowerdir failed" > /dev/kmsg 2>/dev/null
        fi
    fi
fi

exit 0
