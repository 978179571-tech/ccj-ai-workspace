# CCJ AI Workspace

一个面向 Windows 的本地 AI 开发工作台。双击启动器，通过 Docker Desktop 运行独立的 Linux 图形桌面，并在统一界面中管理部署、工作目录、网络代理设置及 Claude Code 官方客户端。

![CCJ AI Workspace 控制面板预览](docs/preview.png)

## 快速开始

### 1. 准备 Windows

- Windows 11 64 位，建议 16 GB 内存，至少 15 GB 可用磁盘空间。
- 启用 WSL 2，按 [微软官方说明](https://learn.microsoft.com/windows/wsl/install) 安装。
- 安装 [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/)，完成首次启动并选择 WSL 2 Linux 容器引擎。

如果此前已配置 Docker Desktop，无需重新安装。请遵守 Docker Desktop 的适用许可条款。

### 2. 一键创建工作桌面

1. 从 GitHub 下载源码 ZIP，解压到本地目录。
2. 双击 `Start.bat`。首次启动会拉取 Linux 工作桌面镜像，需要一些时间与磁盘空间。
3. 界面显示工作桌面运行中后，点击「打开桌面」。默认地址为 `http://127.0.0.1:3100`。
4. 点击「安装官方客户端」，即可安装 Claude Code 的稳定版本。也可从 Linux 桌面的应用菜单启动 `CCJ Claude Code`，首次运行时会引导安装。

Claude Code 是额外安装的软件，需要按照其官方 [安装文档](https://code.claude.com/docs/en/setup) 及 [支持地区政策](https://www.anthropic.com/legal/supported-regions) 取得使用资格和账户凭证。

### 3. 使用自己的项目

工作台默认创建项目目录下的 `workspace/` 文件夹，并映射为 Linux 中的 `/workspace`。在控制面板里可以更换为另一个现有目录，保存后重新部署即可让容器使用新目录。

工作目录是双向读写映射，请只选择允许容器访问的文件。应用和登录状态所在的数据卷独立于工作目录。

## 配置说明

| 选项 | 默认值 | 说明 |
| --- | --- | --- |
| 本机端口 | `3100` | 桌面仅绑定本机回环地址 |
| 内存上限 | `4 GB` | 按实际可用内存调整 |
| 工作目录 | `./workspace` | 挂载到 Linux `/workspace` |
| HTTP(S) 代理 | 空 | 选填，例如 `http://host.docker.internal:7897`，适用于支持常见代理环境变量的应用 |

保存配置后再次点击部署并启动，Docker Compose 会应用新的配置。代理项是标准应用代理环境变量，不能保证每个应用的流量都经过代理。

`docker compose stop` 仅停止容器。工作目录及应用配置卷保留。用户登录凭证由对应应用处理，部署包不会提供账号或 API 密钥。

## 命令行使用

控制面板是推荐的 Windows 入口。高级用户可以将 `.env.example` 复制为 `.env` 后按需编辑并使用标准 Docker Compose 命令：

```powershell
docker compose up -d --build
docker compose ps
docker compose stop
```

安装 Claude Code：

```powershell
docker compose exec -T --user abc workspace /usr/local/bin/ccj-install-claude
```

更新客户端可在 Linux 桌面内使用其官方命令。更新桌面底层镜像：

```powershell
docker compose build --pull
docker compose up -d
```

## 项目结构

```text
CCJ AI Workspace/
  Start.bat                Windows 启动入口
  app/                     原创 WPF 控制面板与管理逻辑
  desktop/                 Linux 桌面镜像构建和可选工具安装入口
  compose.yml              容器运行配置
  .env.example             命令行配置示例
```

`.ccj-settings.json`、`.env`、项目工作文件和日志不应提交到公共仓库。容器画像及应用数据保存在 Docker 数据卷中。

## 网络和安全

这是一个本地工具工作环境。控制面板只启动固定的 Docker Compose 操作；图形桌面的端口绑定为 `127.0.0.1`，请避免将它暴露给局域网或公网。容器可以读取并修改用户选定的工作目录。它提供独立的运行环境，但不能作为执行不可信代码的完整安全沙箱。

本项目没有内置代理节点、订阅账号或地区身份变更功能。请使用具有权限的网络和 AI 服务。

## 许可与第三方组件

CCJ AI Workspace 自有启动器、控制面板、文档与配置采用 [MIT License](LICENSE)。Linux 工作桌面来自 [LinuxServer.io Webtop](https://docs.linuxserver.io/images/docker-webtop/)，容器运行由 [Docker Desktop](https://docs.docker.com/desktop/) 提供；Claude Code 由 Anthropic 提供。以上软件各自适用其许可和服务条款。本项目与各第三方品牌无隶属关系。

## English overview

CCJ AI Workspace is an independent Windows launcher for a local Docker-powered Linux development desktop. Double-click `Start.bat` after installing Docker Desktop with the WSL 2 backend, open the workspace, and install the official Claude Code client if eligible. Project files live under `/workspace`; desktop settings persist in a named volume.
