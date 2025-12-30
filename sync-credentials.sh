#!/bin/bash
# Codex OAuth 登录脚本
# 通过 CLIProxyAPI 的 OAuth 登录获取 Codex 凭证，存入 auth-dir

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}ℹ️  $1${NC}"; }
log_success() { echo -e "${GREEN}✅ $1${NC}"; }
log_warn() { echo -e "${YELLOW}⚠️  $1${NC}"; }
log_error() { echo -e "${RED}❌ $1${NC}"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLI_PROXY_BIN="$SCRIPT_DIR/CLIProxyAPI/cli-proxy-api"
CONFIG_FILE="$SCRIPT_DIR/CLIProxyAPI/config.yaml"
AUTH_DIR="$HOME/.cli-proxy-api"

echo "======================================"
echo "  Codex OAuth 登录工具"
echo "======================================"
echo ""

if [ ! -x "$CLI_PROXY_BIN" ]; then
    log_error "CLIProxyAPI 二进制不存在: $CLI_PROXY_BIN"
    log_info "请先构建: cd CLIProxyAPI && go build -o cli-proxy-api ./cmd/server"
    exit 1
fi
if [ ! -f "$CONFIG_FILE" ]; then
    log_error "配置文件不存在: $CONFIG_FILE"
    log_info "请先创建: cp CLIProxyAPI/config.yaml.example CLIProxyAPI/config.yaml"
    exit 1
fi

mkdir -p "$AUTH_DIR"

find_codex_auth() {
    if command -v python3 &> /dev/null; then
        python3 - <<'PY'
import glob
import json
import os
import sys

auth_dir = os.path.expanduser("~/.cli-proxy-api")
paths = sorted(glob.glob(os.path.join(auth_dir, "*.json")))
for path in paths:
    basename = os.path.basename(path)
    if basename.startswith("codex-"):
        print(path)
        sys.exit(0)
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        continue
    provider = str(data.get("provider", "")).lower()
    if provider in ("codex", "openai"):
        print(path)
        sys.exit(0)
    # Heuristic for OAuth token files that do not include provider.
    if data.get("id_token") and data.get("access_token") and data.get("email"):
        print(path)
        sys.exit(0)
sys.exit(1)
PY
    else
        ls "$AUTH_DIR"/codex-*.json 2>/dev/null | head -1
    fi
}

EXISTING_AUTH="$(find_codex_auth || true)"
if [ -n "$EXISTING_AUTH" ] && [ -z "${FORCE_LOGIN:-}" ]; then
    log_success "已检测到 Codex OAuth 凭证: $EXISTING_AUTH"
    log_info "如需重新登录，请运行: FORCE_LOGIN=1 ./sync-credentials.sh"
    exit 0
fi

log_info "开始 Codex OAuth 登录..."
log_info "本地回调端口为 1455（如被占用请先释放）"

LOGIN_ARGS=()
if [ -n "${CODEX_NO_BROWSER:-}" ]; then
    LOGIN_ARGS+=(--no-browser)
    log_info "使用 --no-browser，请复制终端输出的登录链接"
fi

"$CLI_PROXY_BIN" --config "$CONFIG_FILE" --codex-login "${LOGIN_ARGS[@]}"

NEW_AUTH="$(find_codex_auth || true)"
if [ -n "$NEW_AUTH" ]; then
    log_success "OAuth 凭证已写入: $NEW_AUTH"
else
    log_error "未检测到 OAuth 凭证文件（auth-dir: $AUTH_DIR）"
    log_info "请重试: $CLI_PROXY_BIN --config $CONFIG_FILE --codex-login"
    exit 1
fi
