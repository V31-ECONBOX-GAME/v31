# Istio Ambient

Argo CD 从 `infrastructure/kubernetes/apps/istio` 部署 Istio 1.32.2。业务 Pod 使用 Ambient 模式。每个节点的 ztunnel 代理四层流量，网格内的七层处理和外部入口分别由两个 Envoy 代理承担。[Istio Ambient 安装文档](https://istio.io/latest/docs/ambient/install/helm/)

| 流量 | 配置 | 用途 |
| --- | --- | --- |
| 网格内访问 `istio-apps` 中的 Service | `istio-apps/waypoint`，GatewayClass 为 `istio-waypoint` | 目的端 Envoy waypoint 处理 HTTP、gRPC 流量，可绑定 L7 路由和策略。 |
| 从集群外访问 | Istio Gateway `istio-ingress/ingress` | Cilium 为 `istio-ingressgateway` Service 分配 LoadBalancer IP，入口 Envoy 监听 HTTP 80。业务应用通过 VirtualService 声明域名、路径和后端 Service。 |

`istio-apps` 已设置 `istio.io/dataplane-mode: ambient` 和 `istio.io/use-waypoint: waypoint`。部署在其中的业务 Service 会使用该 waypoint。`istio.io/ingress-use-waypoint: "true"` 使来自入口网关的请求也经过目的端 waypoint。其他业务命名空间可以参照这两个清单部署各自的 waypoint 和标签。[命名空间](namespaces.yaml) · [Waypoint](waypoint.yaml) · [Istio waypoint 流量说明](https://istio.io/latest/docs/ambient/usage/waypoint/)

## 首次部署

已有集群先按仓库的 Kubespray 更新流程应用 Cilium 配置，使 Istio CNI 可以串联到 Cilium，并保留 Pod 内发往 Service 的原始目标地址。Ambient 使用 iptables masquerading。[仓库更新步骤](../../../kubespray/README.md#update) · [Cilium 配置要求](https://docs.cilium.io/en/stable/network/servicemesh/istio/) · [Ambient 平台要求](https://istio.io/latest/docs/ambient/install/platform-prerequisites/#cilium)

```bash
kubectl -n kube-system rollout status daemonset/cilium
kubectl -n kube-system get configmap cilium-config \
  -o jsonpath='{.data.bpf-lb-sock-hostns-only}{"\n"}{.data.cni-exclusive}{"\n"}{.data.enable-bpf-masquerade}{"\n"}'
```

预期依次输出 `true`、`false`、`false`。将配置推送到 Argo CD 已连接的仓库后，如果尚未注册 Application，在仓库内执行：

```bash
argocd app create istio \
  --repo "$(git remote get-url origin)" \
  --path infrastructure/kubernetes/apps/istio \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace istio-system \
  --sync-policy automated
```

Argo CD 先同步 Istio 和 Kubernetes Gateway API 的 CRD，再安装 istiod、Istio CNI 和 ztunnel，最后创建入口和 waypoint。

## 验证

```bash
kubectl -n istio-system rollout status deployment/istiod
kubectl -n kube-system rollout status daemonset/istio-cni-node
kubectl -n istio-system rollout status daemonset/ztunnel
kubectl -n istio-apps wait --for=condition=Programmed --timeout=5m gateway.gateway.networking.k8s.io/waypoint
kubectl -n istio-ingress rollout status deployment/istio-ingressgateway
kubectl -n istio-ingress get gateway.networking.istio.io/ingress
kubectl -n istio-ingress get svc istio-ingressgateway
```

将业务 Service 部署到 `istio-apps` 后，可用 `istioctl ztunnel-config service` 检查其 `WAYPOINT` 列，再用 `istioctl proxy-status` 检查两个 Envoy 代理是否已与控制面同步。
