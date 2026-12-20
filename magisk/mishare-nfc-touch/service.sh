#!/system/bin/sh
# MiShare NFC Touch Share Enabler — late_start 服务脚本
# 作用：
#   1) 兜底重新注入 nfc_mitouch_version=1（个别 ROM 会在 post-fs-data 之后重置属性）
#   2) 首次安装后把「贴贴分享」开关置为开启，与原生支持机型一致；
#      用标记文件保证只在首次生效，之后完全尊重用户在设置里的手动开关。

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

    # 兜底重申属性
    CUR="$($RP nfc_mitouch_version 2>/dev/null)"
    [ "$CUR" != "1" ] && $RP nfc_mitouch_version 1 2>/dev/null

    # 首次安装：打开「贴贴分享」开关，写标记避免以后覆盖用户选择
    MARKER="$MODDIR/.mishare_touch_initialized"
    if [ ! -f "$MARKER" ]; then
        settings put system mishare_near_share 1 2>/dev/null
        : > "$MARKER" 2>/dev/null
    fi
) &
