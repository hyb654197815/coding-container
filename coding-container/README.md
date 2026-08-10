# Orca Coding Container

这是一个独立的开发容器项目。它只使用 Orca 的发布版 AppImage 运行
`orca serve`，不会把 Orca 源码复制进容器构建上下文。

容器内置 Python、Node.js、JDK 17、Maven、Git、Codex、Claude Code 和
Orca Browser。项目代码通过 `workspace/` 挂载，用户通过 Orca Web 配对后
操作容器内的终端和 agent。

容器默认以 root 运行，根文件系统和工作区可写，允许直接执行
`npm/pnpm/pip/apt` 安装以及修改系统级依赖。该模式适合隔离的本地开发
容器，不适合暴露到不可信用户或公网。

## 目录

```text
coding-container/
  Dockerfile                  # 开发工具和 Orca runtime 镜像
  docker-compose.yml           # 单服务运行编排
  entrypoint.sh                # 卷初始化、认证和 Orca 启动
  sync-host-config.ps1         # 从本机 Codex/Claude 配置刷新 .env
  sync-host-config.sh          # Linux/macOS 配置同步入口
  show-pairing.ps1             # 从启动日志提取 pairing URL/Web URL
  show-pairing.sh               # Linux/macOS 配对信息入口
  .env.example                 # 非敏感配置模板
  config/                      # 本机配置和 SSH 私钥，已忽略
  workspace/                   # 挂载给容器的项目目录，已忽略
```

Orca 当前没有公开的官方 Docker 基础镜像；默认镜像是
`maven:3.9-eclipse-temurin-17`，构建时下载固定 URL 指向的 Orca AppImage。
团队可以将 `CODING_BASE_IMAGE` 改成自己的已扫描基础镜像，但该镜像需要
提供 Debian/Ubuntu 运行环境和 JDK/Maven 路径兼容性。

## 快速开始

```powershell
cd coding-container
Copy-Item .env.example .env
New-Item -ItemType Directory -Force workspace, config/codex, config/claude, config/ssh | Out-Null
.\sync-host-config.ps1

# 可选：导入 GitHub SSH 私钥、公钥和 known_hosts
Copy-Item "$HOME\.ssh\id_*", "$HOME\.ssh\known_hosts" config/ssh -ErrorAction SilentlyContinue

docker compose up --build -d
docker compose logs -f orca-coding
.\show-pairing.ps1
```

Linux/macOS（Bash）：

```bash
cd coding-container
cp .env.example .env
mkdir -p workspace config/codex config/claude config/ssh
bash ./sync-host-config.sh
cp "$HOME"/.ssh/id_* "$HOME"/.ssh/known_hosts config/ssh/ 2>/dev/null || true
docker compose up --build -d
bash ./show-pairing.sh
```

Linux/macOS 需要 Docker Compose v2、Bash 和 `jq`。

打开日志中的 `webClientUrl`，或访问 `http://127.0.0.1:6768/web-index.html`
后输入 pairing URL。远程访问时将 `.env` 中的 `ORCA_PAIRING_ADDRESS` 设置为
客户端可访问的主机名或 IP，不能设置为 `0.0.0.0`。

`Pairing URL or code` 输入框可以直接粘贴完整的 `orca://pair?code=...`，
不需要手工拆分 code。配置地址示例：

```dotenv
# 当前电脑浏览器访问
ORCA_PAIRING_ADDRESS=127.0.0.1

# 局域网其他设备访问，替换为运行 Docker 的主机 IP
ORCA_PAIRING_ADDRESS=192.168.1.20
```

修改 `.env` 后执行 `docker compose up -d --force-recreate`，再运行
`./show-pairing.ps1` 或 `bash ./show-pairing.sh` 获取新 URL。
`docker compose restart` 不会更新已加载的环境变量。

## 配置来源

- `sync-host-config.ps1`/`sync-host-config.sh` 从 `~/.codex/config.toml`、`~/.codex/auth.json`
  和 `~/.claude/settings.json` 提取模型、base URL 和 API key/token 到本地
  `.env`。`.env` 不会进入镜像或 Git。
- 入口脚本只导入可移植的认证/settings 文件，并生成 Linux 兼容的 Codex
  `config.toml`，不会复制宿主机 Windows MCP 命令和路径。
- `config/ssh`、`config/codex` 和 `config/claude` 以可写方式挂载，入口会
  同步到运行时目录。它们包含凭据，必须保持在本机忽略目录中；没有 SSH
  私钥时请使用 HTTPS remote。

## 常用命令

```powershell
docker compose ps
docker compose exec -T -u coder orca-coding python3 --version
docker compose exec -T -u coder orca-coding codex --version
docker compose exec -T -u coder orca-coding claude --version
docker compose exec -T -u coder orca-coding orca status --json
docker compose restart
docker compose down                 # 保留命名卷
```

生产环境请固定 `ORCA_APPIMAGE_URL` 和 `ORCA_SHA256`，并通过反向代理或
VPN 暴露 6768；pairing URL 应按密码处理。若需要重新启用隔离，可恢复
Compose 的非 root、只读文件系统和 capability 限制。
