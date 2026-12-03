#!/usr/bin/env bash
set -Eeuo pipefail

apply_sshd_config() {
    local conf=/etc/ssh/sshd_config
    local backup tmp effective
    local -a required=(
        "port 2028"
        "addressfamily inet"
        "listenaddress 0.0.0.0:2028"
        "permitrootlogin yes"
        "pubkeyauthentication yes"
        "passwordauthentication yes"
        "kbdinteractiveauthentication no"
        "permitemptypasswords no"
        "usepam yes"
        "maxauthtries 3"
        "maxsessions 10"
        "allowagentforwarding no"
        "allowtcpforwarding yes"
        "gatewayports no"
        "x11forwarding no"
        "permittunnel no"
        "clientaliveinterval 60"
        "clientalivecountmax 30"
        "usedns no"
        "permituserenvironment no"
        "subsystem sftp /usr/lib/openssh/sftp-server"
    )

    [[ $EUID -eq 0 ]] || {
        echo "请使用 root 权限运行"
        return 1
    }

    [[ -f $conf && ! -L $conf ]] || {
        echo "配置文件不存在或不是普通文件：$conf"
        return 1
    }

    command -v sshd >/dev/null || {
        echo "未找到 sshd"
        return 1
    }

    backup=$(mktemp "${conf}.bak.XXXXXX")
    cp -a -- "$conf" "$backup"
    echo "备份：$backup"

    tmp=$(mktemp /etc/ssh/.sshd_config.XXXXXX)

    cat >"$tmp" <<'EOF'
# 加载额外配置；注意检查其中是否有与本文件冲突的设置
#Include /etc/ssh/sshd_config.d/*.conf

# 监听 IPv4 端口
Port 2028
AddressFamily inet
ListenAddress 0.0.0.0

# 仅允许密钥认证
# Important: set "PermitRootLogin no" if sshd is only valid for common user
PermitRootLogin yes
PubkeyAuthentication yes
# Important: set "PasswordAuthentication no" if keys are used
PasswordAuthentication yes
KbdInteractiveAuthentication no
PermitEmptyPasswords no
UsePAM yes
AuthorizedKeysFile .ssh/authorized_keys

# 登录与会话限制
LoginGraceTime 60
StrictModes yes
MaxAuthTries 3
MaxSessions 10
MaxStartups 10:30:60

# 默认关闭转发功能
AllowAgentForwarding no
# Important: "AllowTcpForwarding yes" is often used for remote desktop tcp, set "no" if not used
AllowTcpForwarding yes
GatewayPorts no
X11Forwarding no
PermitTunnel no

# 断开长时间无响应的连接
ClientAliveInterval 60
ClientAliveCountMax 30

# 其他设置
UseDNS no
PermitUserEnvironment no
PrintMotd yes
PermitEmptyPasswords no
PermitUserEnvironment no

# SFTP 子系统
Subsystem sftp /usr/lib/openssh/sftp-server
EOF

    chmod 600 "$tmp"
    chown root:root "$tmp"

    if ! sshd -t -f "$tmp"; then
        echo "配置语法检查失败，未修改原文件"
        rm -f -- "$tmp"
        return 1
    fi

    effective=$(sshd -T -f "$tmp") || {
        rm -f -- "$tmp"
        return 1
    }

    for setting in "${required[@]}"; do
        if ! grep -Fxq -- "$setting" <<<"$effective"; then
            echo "有效配置检查失败：缺少或冲突于 $setting"
            rm -f -- "$tmp"
            return 1
        fi
    done

    mv -f -- "$tmp" "$conf"
    echo "配置已更新，原文件备份位于：$backup"
    echo "尚未重启或重新加载 SSH 服务"
}

apply_sshd_config
