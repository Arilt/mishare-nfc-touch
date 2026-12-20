#!/system/bin/sh
# MiShare NFC Touch Share Enabler — late_start 服务脚本
# 作用：
#   1) 兜底重申 ro.vendor.nfc.mitouch=1（个别 ROM 会在 post-fs-data 之后重置属性）
#   2) 首次安装后把「贴贴分享」相关开关置为开启，与原生支持机型一致；
#      用标记文件保证只在首次生效，之后完全尊重用户在设置里的手动开关。
# 说明：真正的「碰一碰传输」门控由 post-fs-data 的属性注入 + sepolicy.rule 放行共同
#       决定；本脚本只负责开关状态，不直接设置 nfc.mitouch.share.enable/target.type
#       ——这两个属性由 NfcMiTouchUtils 状态机在开关打开时自行 enableMitouchConfig，
#       手动写入反而会被其 disableMitouchConfig 回写覆盖。

MODDIR=${0%/*}

if command -v resetprop >/dev/null 2>&1; then
    RP="resetprop"
elif [ -x /product/bin/resetprop ]; then
    RP="/product/bin/resetprop"
elif [ -x /system/bin/resetprop ]; then
    RP="/system/bin/resetprop"
else
    exit 1
fi

# 等待系统启动完成再操作 settings（后台执行，不阻塞开机）
(
    i=0
    while [ "$i" -lt 60 ]; do
        [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && break
        sleep 2
        i=$((i + 1))
    done

    # 兜底重申决定性门控属性（ro. 属性需 -n 绕过 property service）
    $RP -n ro.vendor.nfc.mitouch 1 2>/dev/null

    # 首次安装：在属性判定已生效后再打开「贴贴分享」开关，写标记避免以后覆盖用户选择
    MARKER="$MODDIR/.mishare_touch_initialized"
    if [ ! -f "$MARKER" ]; then
        sleep 5
        settings put system mishare_near_share 1 2>/dev/null
        : > "$MARKER" 2>/dev/null
    fi
) &
