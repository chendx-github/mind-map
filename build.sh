#!/usr/bin/env bash
# 构建并推送思绪思维导图 Web 版镜像（镜像内源码 = 本仓库 web/ + patches/ 中的补丁）
#   用法: ./build.sh [tag]        默认 1.0.1
set -euo pipefail

case "${1:-}" in -h|--help) sed -n '2,3p' "$0"; exit 0 ;; esac

TAG="${1:-1.0.1}"
IMAGE="pcbme-wx.scc.com.cn:2443/library/mind-map:${TAG}"

cd "$(dirname "$0")"

# 1. 构建（补丁在 Dockerfile 内 patch -p1 应用，源码树保持与上游一致）
podman build -t "$IMAGE" -f Dockerfile.k8s .

# 2. 本地自测
podman rm -f mm-test >/dev/null 2>&1 || true
podman run -d --rm --name mm-test -p 18800:8080 "$IMAGE" >/dev/null
sleep 3
curl -fsS -o /dev/null -w ">> 本地 /healthz: %{http_code}\n" http://127.0.0.1:18800/healthz
podman rm -f mm-test >/dev/null 2>&1 || true

# 3. 推送
podman push "$IMAGE"
echo ">> 完成: $IMAGE"
echo ">> 改 mind-map.yaml 里的 image tag 后 kubectl apply -f mind-map.yaml"
