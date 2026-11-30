
#!/usr/bin/env bash
#
# Debian 系统清理脚本
# 适用：Debian 11 / 12 / 13
#
# 用法：
#   sudo bash debian-clean.sh
#   sudo bash debian-clean.sh --dry-run
#   sudo bash debian-clean.sh --deep
#

set -Eeuo pipefail

DRY_RUN=0
DEEP=0

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --deep)    DEEP=1 ;;
        *)
            echo "未知参数: $arg"
            exit 1
            ;;
    esac
done

if [[ $EUID -ne 0 ]]; then
    echo "请使用 root 权限运行：sudo bash $0"
    exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
    echo "错误：未找到 apt-get"
    exit 1
fi

log() {
    echo
    echo "========== $* =========="
}

run() {
    if [[ $DRY_RUN -eq 1 ]]; then
        echo "[模拟执行] $*"
    else
        "$@"
    fi
}

# 清理前磁盘空间
log "清理前磁盘空间"
df -h /

# 1. 更新软件包索引
log "更新软件包索引"
run apt-get update

# 2. 修复损坏的依赖
log "检查并修复依赖"
if [[ $DRY_RUN -eq 0 ]]; then
    apt-get check || apt-get -f install
else
    apt-get check || true
fi

# 3. 清理已下载的软件包缓存
log "清理 APT 缓存"
run apt-get clean

# 4. 清理过期的软件包缓存
run apt-get autoclean

# 5. 删除不再需要的孤立依赖
log "清理孤立依赖"
run apt-get autoremove --purge

# 6. 清理残留配置的软件包
log "清理残留配置"
if [[ $DRY_RUN -eq 1 ]]; then
    dpkg -l | awk '/^rc/ {print $2}'
    echo "[模拟执行] 清理残留配置包"
else
    dpkg -l | awk '/^rc/ {print $2}' |
        xargs -r dpkg --purge
fi

# 7. 清理 systemd 日志
log "清理 systemd 日志"
if command -v journalctl >/dev/null 2>&1; then
    if [[ $DRY_RUN -eq 1 ]]; then
        journalctl --disk-usage
    else
        journalctl --vacuum-time=7d
    fi
fi

# 8. 清理临时文件
log "清理临时文件"
if [[ $DRY_RUN -eq 1 ]]; then
    echo "[模拟执行] 清理 /tmp 和 /var/tmp 中超过 7 天的普通文件"
else
    find /tmp -xdev -type f -mtime +7 -delete 2>/dev/null || true
    find /var/tmp -xdev -type f -mtime +7 -delete 2>/dev/null || true
fi

# 9. 深度清理
if [[ $DEEP -eq 1 ]]; then
    log "深度清理"

    # 清理用户缓存（仅 root 用户）
    if [[ $DRY_RUN -eq 0 ]]; then
        find /root/.cache -mindepth 1 -maxdepth 1 \
            -exec rm -rf -- {} + 2>/dev/null || true
    else
        echo "[模拟执行] 清理 /root/.cache"
    fi

    # 清理旧版内核依赖（由 APT 判断）
    run apt-get autoremove --purge
fi

# 10. 清理完成
log "清理完成"

df -h /

echo
echo "系统清理完成！"
