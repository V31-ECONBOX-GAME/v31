## 1. Install kubectl and helm

```bash
../../kubespray/scripts/kubectl.sh install
```
```bash
../../kubespray/scripts/kubectl.sh status
```

## 2. Install helmfile

```bash
../../kubespray/scripts/helmfile.sh install
```
```bash
../../kubespray/scripts/helmfile.sh status
```

## 3. Deploy

```bash
helmfile -f topolvm/helmfile.yaml apply
```

## 4. Use

```bash
helm list -A
```
```bash
helmfile -f topolvm/helmfile.yaml status
```

## Upgrade

```bash
helmfile -f topolvm/helmfile.yaml diff
```
```bash
helmfile -f topolvm/helmfile.yaml apply
```

## Delete

```bash
helmfile -f topolvm/helmfile.yaml destroy
```
