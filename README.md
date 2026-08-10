# Coding Container

通过 Web 控制一个包含 Python、Node.js、JDK 17、Maven、Git、Codex 和 Claude Code 的开发容器。

## 前置条件

- Windows、macOS 或 Linux
- Docker Desktop / Docker Engine 和 Compose v2
- Windows 使用 PowerShell；Linux/macOS 使用 Bash 和 `jq`

## 快速启动

```powershell
cd coding-container
Copy-Item .env.example .env
New-Item -ItemType Directory -Force workspace, config/codex, config/claude, config/ssh | Out-Null
.\sync-host-config.ps1

# 可选：启用 GitHub SSH clone/push
Copy-Item "$HOME\.ssh\id_*", "$HOME\.ssh\known_hosts" config/ssh -ErrorAction SilentlyContinue

docker compose up --build -d
```

Linux/macOS（Bash）：

```bash
cd coding-container
cp .env.example .env
mkdir -p workspace config/codex config/claude config/ssh
bash ./sync-host-config.sh
cp "$HOME"/.ssh/id_* "$HOME"/.ssh/known_hosts config/ssh/ 2>/dev/null || true
docker compose up --build -d
```

查看容器状态：

```powershell
docker compose ps
docker compose logs -f orca-coding
```

## 连接 Web

获取当前配对信息：

```powershell
.\show-pairing.ps1
```

Linux/macOS：

```bash
bash ./show-pairing.sh
```

浏览器打开脚本输出的 `Web URL`。在 `Pairing URL or code` 中粘贴完整的
`orca://pair?code=...`，即可进入容器工作区。

默认只允许本机访问：

```dotenv
ORCA_PAIRING_ADDRESS=127.0.0.1
ORCA_PORT=6768
```

局域网访问时，将 `ORCA_PAIRING_ADDRESS` 改为运行 Docker 主机的局域网 IP，
然后重新创建服务：

```powershell
docker compose up -d --force-recreate
```

不要把 `ORCA_PAIRING_ADDRESS` 设置为 `0.0.0.0`。

## 配置 API 和 Git

`sync-host-config.ps1`（Windows）或 `sync-host-config.sh`（Linux/macOS）会从本机以下位置提取配置到本地 `.env`：

- `$HOME\.codex\config.toml` 和 `$HOME\.codex\auth.json`
- `$HOME\.claude\settings.json`

不使用自动同步时，也可以直接编辑 `.env` 中的 `OPENAI_*`、`CODEX_*` 和
`ANTHROPIC_*` 变量。修改后执行：

```powershell
docker compose up -d --force-recreate
```

Git 提交身份由 `GIT_USER_NAME` 和 `GIT_USER_EMAIL` 设置；SSH 私钥放入
`config/ssh` 后即可使用 `git@github.com:` remote。

## 验证环境

```powershell
docker compose exec -T orca-coding python3 --version
docker compose exec -T orca-coding node --version
docker compose exec -T orca-coding java -version
docker compose exec -T orca-coding mvn -version
docker compose exec -T orca-coding codex --version
docker compose exec -T orca-coding claude --version
docker compose exec -T orca-coding orca status --json
```

## 停止和更新

```powershell
docker compose down       # 保留命名卷和 workspace
docker compose restart    # 仅重启，不重新构建
docker compose up --build -d
```

默认容器以 root、可写根文件系统和 privileged 模式运行，适合可信代码的隔离开发环境；
不要将 6768 直接暴露给不可信用户或公网。

更多容器设计说明见 [coding-container/README.md](coding-container/README.md)。
