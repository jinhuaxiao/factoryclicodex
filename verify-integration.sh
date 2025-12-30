#!/bin/bash
# 集成验证脚本
# 检查 Droid + Codex OAuth + CLIProxyAPI 集成状态

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_pass() { echo -e "${GREEN}✅ PASS${NC}: $1"; }
log_fail() { echo -e "${RED}❌ FAIL${NC}: $1"; }
log_warn() { echo -e "${YELLOW}⚠️  WARN${NC}: $1"; }
log_info() { echo -e "${BLUE}ℹ️  INFO${NC}: $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILURES=0

echo "======================================"
echo "  Droid + Codex OAuth 集成验证"
echo "======================================"
echo ""

# 1. 检查 OAuth 凭证
echo "📋 检查 OAuth 凭证..."
echo "---"

AUTH_DIR="$HOME/.cli-proxy-api"
AUTH_FILE=""

if [ -d "$AUTH_DIR" ]; then
    if command -v python3 &> /dev/null; then
        AUTH_FILE=$(python3 - <<'PY'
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
    if data.get("id_token") and data.get("access_token") and data.get("email"):
        print(path)
        sys.exit(0)
sys.exit(1)
PY
        ) || true
    else
        AUTH_FILE=$(ls "$AUTH_DIR"/codex-*.json 2>/dev/null | head -1 || true)
    fi
fi

if [ -n "$AUTH_FILE" ]; then
    log_pass "OAuth 凭证存在: $AUTH_FILE"
    if python3 -c "import json; json.load(open('$AUTH_FILE'))" 2>/dev/null; then
        log_pass "OAuth 凭证 JSON 格式有效"
    else
        log_fail "OAuth 凭证 JSON 格式无效"
        ((FAILURES++))
    fi
else
    log_fail "未检测到 OAuth 凭证文件 (auth-dir: $AUTH_DIR)"
    log_info "运行 ./sync-credentials.sh 或 ./CLIProxyAPI/cli-proxy-api --codex-login"
    ((FAILURES++))
fi

echo ""

# 2. 检查 CLIProxyAPI 配置
echo "📋 检查 CLIProxyAPI..."
echo "---"

# 检查 CLIProxyAPI 进程
if pgrep -f "cli-proxy-api" > /dev/null; then
    log_pass "CLIProxyAPI 正在运行"
    PID=$(pgrep -f "cli-proxy-api" | head -1)
    log_info "PID: $PID"
else
    log_warn "CLIProxyAPI 未运行"
    log_info "运行 ./setup.sh 启动（或参考 setup.sh 中的启动命令）"
fi

# 检查端口
if command -v lsof &> /dev/null; then
    if lsof -i :8317 > /dev/null 2>&1; then
        log_pass "端口 8317 已监听"
    else
        log_warn "端口 8317 未监听"
    fi

    if lsof -i :8318 > /dev/null 2>&1; then
        log_pass "端口 8318 已监听 (CLIProxyAPI 上游)"
    else
        log_warn "端口 8318 未监听 (CLIProxyAPI 上游)"
    fi
fi

# 测试代理端点
if curl -s --connect-timeout 2 http://localhost:8317 > /dev/null 2>&1; then
    log_pass "CLIProxyAPI 端点可访问"
else
    log_warn "CLIProxyAPI 端点不可访问 (代理可能未启动)"
fi

echo ""

# 3. 检查 Droid 配置
echo "📋 检查 Droid 配置..."
echo "---"

# 检查 Droid 安装
if command -v droid &> /dev/null; then
    DROID_VERSION=$(droid --version 2>/dev/null || echo "unknown")
    log_pass "Droid 已安装 (版本: $DROID_VERSION)"
else
    log_fail "Droid 未安装"
    ((FAILURES++))
fi

# 检查 Droid 配置
FACTORY_CONFIG="$HOME/.factory/config.json"
if [ -f "$FACTORY_CONFIG" ]; then
    log_pass "Droid 配置存在: $FACTORY_CONFIG"
    
    # 检查自定义模型
    if grep -q "custom_models" "$FACTORY_CONFIG" 2>/dev/null; then
        MODEL_COUNT=$(grep -c '"model"' "$FACTORY_CONFIG" 2>/dev/null || echo "0")
        log_pass "配置了 $MODEL_COUNT 个自定义模型"
        
        # 检查是否指向本地代理
        if grep -q "127.0.0.1:8317" "$FACTORY_CONFIG" 2>/dev/null; then
            log_pass "模型配置指向本地代理 (127.0.0.1:8317)"
        elif grep -q "localhost:8317" "$FACTORY_CONFIG" 2>/dev/null; then
            log_pass "模型配置指向本地代理 (localhost:8317)"
        fi
    else
        log_warn "没有配置自定义模型"
    fi
else
    log_fail "Droid 配置不存在: $FACTORY_CONFIG"
    log_info "运行 ./setup.sh 创建"
    ((FAILURES++))
fi

echo ""
echo "======================================"
echo "  验证结果"
echo "======================================"
echo ""

if [ $FAILURES -eq 0 ]; then
    echo -e "${GREEN}✅ 所有关键检查通过！${NC}"
    echo ""
    echo "下一步："
    echo "  1. 确保代理正在运行: ./setup.sh"
    echo "  2. 启动 Droid: droid"
    echo "  3. 选择自定义模型: /model → gpt-5.2"
else
    echo -e "${RED}❌ 有 $FAILURES 项检查失败${NC}"
    echo ""
    echo "建议运行: ./setup.sh"
fi
echo ""
