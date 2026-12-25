# 此 Fork 的 ChatGPT 桌面版

在原有 Claude、Claude Code、Claude Duet、Google Chrome 和 Update Claude 基础上，
镜像额外安装 OpenAI 官方 Linux ChatGPT APP，并在每次启动时生成 ChatGPT 桌面图标。
原有 Update Claude 入口仍只更新 Claude / Chrome；ChatGPT 通过重新构建镜像更新。

## 安装与运行

照原有流程配置代理、数据卷和 `.env`，然后构建：

```bash
docker compose build desktop
docker compose up -d
```

此 Fork 默认镜像名为 `goldcage-chatgpt:latest`，避免覆盖原来的 `goldcage-desktop:latest`。
如已有 `.env` 显式设置 `DESKTOP_IMAGE`，会使用该设置。
Windows/macOS 启动脚本也使用同一镜像名。

安装包来自官方地址，按 Debian 架构选用 amd64 或 arm64：

```text
https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_amd64.deb
https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_arm64.deb
```

默认地址的版本会变化，需要固定版本时在 `.env` 设置 `CHATGPT_DEB_URL` 和
`CHATGPT_DEB_SHA256`。重新下载 latest 安装包时，使用 `docker compose build --no-cache desktop`。

## 配置持久化

当前应用使用的 Codex 配置文件是 `/config/.codex/config.toml`。
在容器终端可用 `mousepad /config/.codex/config.toml` 编辑，保存后按应用需要重启应用。
该路径位于已经挂载的 `/config` 数据卷中，因此重启或重建容器后继续保留。
登录和应用状态通常也位于 `/config` 下，由同一个数据卷保存；仍应对数据卷做备份。

本 Fork 不写入或覆盖你现有的 `config.toml`，也不把配置、登录状态或密钥打包进镜像/仓库。
持久化的前提是继续使用同一数据卷或 `DATA_DIR`；换成新卷会得到新的个人环境。
普通重启保留容器内的临时安装，但重建只保留持久化目录；ChatGPT 现在已纳入镜像安装流程。

## 桌面

ChatGPT 的 Linux 启动器使用 `--no-sandbox`，与当前容器的运行限制相匹配。
不再生成桌面上的 `关于本桌面·免费开源.txt`；原有菜单署名、许可证等仍保留。
壁纸本轮不作更改。

修改现有桌面挂载或换用新镜像会重建 desktop 容器。切换前先备份数据，
并把后来手动安装的软件纳入构建流程；不要认为它们已经在原始镜像里。
