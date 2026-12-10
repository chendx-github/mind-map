# 思绪思维导图 Web 版 → wxk8s 部署

本仓库是 [wanglin2/mind-map](https://github.com/wanglin2/mind-map) 的 fork，在**上游 `main` 最新提交之上**追加了 K8s 部署相关文件（源码保持与上游一致，只通过 `patches/` 打补丁）。

- 对外地址：**http://10.20.5.73:8800/**（健康检查 `/healthz`）
- 命名空间：`wx`，工作负载：`deploy/mind-map`，服务：`svc/mind-map-svc`
- 镜像：`pcbme-wx.scc.com.cn:2443/library/mind-map:1.0.1`
- 上游基线：`5ee941d`（2026-11-25）

## 新增的文件（全部是部署侧，不侵入上游代码）

| 文件 | 说明 |
|---|---|
| `build.sh` | 一键：构建 → 本地自测 `/healthz` → push 镜像 |
| `Dockerfile.k8s` | 两阶段构建：node:16 构建 `web/` → nginx-unprivileged 托管 8080 |
| `nginx.k8s.conf` | 站点配置：SPA 回退、gzip、`/healthz`、静态缓存 |
| `patches/remove-trial-tip.patch` | 移除「网页版仅供试用」弹窗（`web/src/pages/Edit/components/Edit.vue` 的 `webTip()` 置空） |
| `mind-map.yaml` | Deployment + LoadBalancer Service（MetalLB 共享 IP 10.20.5.73） |
| `.dockerignore` | 构建上下文裁剪（排除 `.git`/`dist`/`assets` 等，加速构建） |
| `README.k8s.md` | 本文件（不改动上游 `README.md`） |

## 构建与发布

```bash
./build.sh 1.0.1      # 不传 tag 默认 1.0.1
```

手动等价命令：

```bash
podman build -t pcbme-wx.scc.com.cn:2443/library/mind-map:1.0.1 -f Dockerfile.k8s .
podman push pcbme-wx.scc.com.cn:2443/library/mind-map:1.0.1
```

补丁在 Dockerfile 里用 `patch -p1` 应用，并用 `grep` 做构建期校验（补丁失效会直接构建失败）。**源码树保持与上游一致**，所以 `git merge upstream/main` 不会冲突；新增补丁放进 `patches/` 并在 Dockerfile 追加一条 `RUN patch` 即可。

本地自测：

```bash
podman run -d --rm --name mm-test -p 18800:8080 pcbme-wx.scc.com.cn:2443/library/mind-map:1.0.1
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18800/healthz
```

## 部署

```bash
kubectl --context wxk8s apply -f mind-map.yaml
kubectl --context wxk8s -n wx rollout status deploy/mind-map
curl -I http://10.20.5.73:8800/
```

升级版本：改 `mind-map.yaml` 里的 image tag，`./build.sh <新tag>` 推镜像后再 `apply`。

## 公用 IP 10.20.5.73 的用法（沿用集群既有约定）

MetalLB 池 `me-task-vue-pool`（`10.20.5.73/32`、`10.20.5.71/32`）。多个 Service 共用同一个 IP，靠 **`metallb.universe.tf/allow-shared-ip`** 注解 + **互不冲突的端口** 实现：

```yaml
metadata:
  annotations:
    metallb.universe.tf/allow-shared-ip: me-task-vue-shared   # 必须与其他服务完全一致
    metallb.universe.tf/loadBalancerIP: 10.20.5.73
spec:
  type: LoadBalancer
  ports:
    - port: 8800        # 对外端口，唯一
      targetPort: http
```

10.20.5.73 已占用端口（新增务必避开）：

| 端口 | 命名空间/服务 |
|---|---|
| 80 | me-task-vue/vue-service |
| 81 | default/nginx-svc |
| 89 | outline/outline-svc |
| 712 | wx/onlyoffice-svc |
| 5101 | wx/mems-webapi-svc |
| 5102 | wx/mems-webui-svc |
| 5230 | wx/memos-svc |
| 8080 | me-task-vue/springboot-service |
| 8600 | wx/webfiles |
| 8700 | wx/drawnix-svc |
| 9200 / 9300 | wx/elasticsearch-svc |
| **8800** | **wx/mind-map-svc（本仓库）** |

## 验证与回滚

```bash
# 验证（不影响既有服务）
for p in 80 81 89 712 5101 5102 5230 8080 8600 8700 8800; do
  printf '%s -> ' $p; curl -s -m 5 -o /dev/null -w '%{http_code}\n' "http://10.20.5.73:$p/"
done

# 回滚（只删本次新增的两个对象，不动其他服务）
kubectl --context wxk8s -n wx delete svc mind-map-svc
kubectl --context wxk8s -n wx delete deploy mind-map
```

## 与上游同步

```bash
git fetch upstream main
git merge upstream/main        # 源码未改动，正常不会冲突
```

## 备注

- 上游 web 演示站首次加载会弹「重要提示 / 网页版仅供试用，请下载客户端获得完整体验」；本仓库构建的镜像已通过 `patches/remove-trial-tip.patch` 去掉（`webTip()` 置空，不动其他逻辑）。
- 导出 PDF/部分高级功能仍可能引导下载客户端，那是功能内提示，不影响使用。
- 该 web 版依赖若干公网资源（模板/AI/主题 CDN：`simple-mind-map.oss-cn-beijing.aliyuncs.com` 等），内网访问时这些功能不可用，核心编辑/导出不受影响。
- 数据保存在浏览器本地（localStorage/IndexedDB），换设备/清缓存会丢失。
