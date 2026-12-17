# Istio

Argo CD 从 `infrastructure/kubernetes/apps/istio` 读取 Kustomize 配置，依次安装 Istio 1.32.2 的 CRD、CNI、控制面和入口网关。控制面在 `istio-system`，网关在 `istio-ingress`，CNI DaemonSet 在 `kube-system`。[Istio Helm 安装文档](https://istio.io/latest/docs/setup/install/helm/)

## 首次部署

集群使用 Cilium 替代 kube-proxy。已有集群先按仓库的 Kubespray 更新流程应用 Cilium 配置，使 Istio 可以加入 CNI 插件链，并保留 Pod 内发往 Service 的原始目标地址。[仓库更新步骤](../../../kubespray/README.md#update) · [Cilium 与 Istio 配置说明](https://docs.cilium.io/en/stable/network/servicemesh/istio/)

```bash
kubectl -n kube-system rollout status daemonset/cilium
kubectl -n kube-system get configmap cilium-config \
  -o jsonpath='{.data.bpf-lb-sock-hostns-only}{"\n"}{.data.cni-exclusive}{"\n"}'
```

预期依次输出 `true` 和 `false`。将配置推送到 Argo CD 已连接的仓库后，如果尚未注册 Application，在仓库内执行：

```bash
argocd app create istio \
  --repo "$(git remote get-url origin)" \
  --path infrastructure/kubernetes/apps/istio \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace istio-system \
  --sync-policy automated
```

## 验证

```bash
kubectl -n kube-system rollout status daemonset/istio-cni-node
kubectl -n istio-system rollout status deployment/istiod
kubectl -n istio-ingress rollout status deployment/istio-ingressgateway
kubectl -n istio-ingress get service istio-ingressgateway
```

网关使用 Cilium 分配的 LoadBalancer 地址。业务应用可在 `istio-ingress` 命名空间创建 Istio `Gateway`，以 `istio: ingressgateway` 选择该网关，再通过 `VirtualService` 将域名和路径指向自己的 Service。

## 接入业务 Pod

在业务命名空间的 Git 清单上添加 `istio-injection: enabled` 标签。同步后滚动重启需要接入的工作负载，新 Pod 会注入 `istio-proxy`。安装了对应版本的 `istioctl` 后，可运行 `istioctl proxy-status` 查看代理与控制面的同步状态。
