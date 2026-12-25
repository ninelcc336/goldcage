# GoldCage Windows HostRun

Windows 适配补丁，由本次协作制作，不是原作者发布的 Windows hostrun。

## 双击使用

1. 保持 Docker Desktop 和 GoldCage 桌面容器运行。
2. 双击 `Enable-HostRun.bat`。需要管理员权限时会出现 Windows UAC 授权。
3. 默认连接当前仓库，沿用 `.env` 的 `CODE_DIR`；未设置时使用仓库父目录下的 `GoldCage-Workspace`，容器路径为 `/workspace/code`。
4. 最后显示 Ready，并在共享目录的 `.hostrun-tests` 子目录生成一个一秒钟的无声测试视频。
5. 在容器里新开 Claude Code / Codex 会话，告诉它使用 `/workspace/code`，用 `hostrun` 调用 Windows 工具。

设置示例：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Setup-HostRun.ps1 -ProjectDir E:\ai-list\goldcage -ShareDir 'E:\我的视频'
```

## 容器中使用

```bash
hostrun --check
cd /workspace/code
hostrun ffmpeg -version
hostrun node render.js
hostrun ffmpeg -i input.mp4 -an output.mp4
hostrun -d render-001 ffmpeg -i input.mp4 -an output.mp4
hostrun --ls
hostrun --wait render-001 -T 30
hostrun --log render-001
hostrun --kill render-001
hostrun -H 'Get-Date'
```

多个参数按原样传给 Windows。单个字符串是 Windows PowerShell 代码。
退出码传回容器；后台任务在 SSH 连接关闭后继续，输出保存在 Windows。
任务名不能重复，等待超时返回 124，任务继续运行。

## 工作原理和文件位置

- 从 Microsoft PowerShell/Win32-OpenSSH 官方发行下载 OpenSSH 10.4.0.0p1 Preview，校验 SHA256 和 Microsoft 数字签名；绕过报“没有注册类”的 Windows 可选组件安装。
- 二进制：`C:\Program Files\GoldCageHostRun\OpenSSH`。
- SSH 服务：`sshd`，自动启动，端口 22222，仅接受容器专用 SSH 公钥，密码登录关闭。容器固定核对服务端公钥。
- 登录账号是运行安装脚本的 Windows 账号。容器通过此通道能以该账号执行 Windows 命令；共享目录不是 SSH 命令权限边界。
- 适配器、配置、后台任务日志：`C:\ProgramData\GoldCageHostRun`。
- Python 是本机已经安装的 Python，FFmpeg、FFprobe、Node.js、Blender 也使用本机已有版本。Blender 自动识别 PATH、标准安装目录和 Windows 注册的安装位置。
- `.env` 修改前保存在上述目录的 `backups`。只设置 `CODE_DIR`，不改登录数据卷、代理配置和既有项目文件。
- Claude 的 `CLAUDE.md` 和 Codex 的 `AGENTS.md` 追加带标记的使用说明，保留原文。首次应新开会话。
- 原 Mac hostrun 在当前容器保存为 `/usr/local/bin/hostrun.mac-original`；本机功能是独立 Windows 适配器。
- 当前容器重启会保留适配器。此 Fork 在重建后会恢复已授权客户端的命令入口；换机器或重新配置时双击 Enable。也可用 `windows/start-with-hostrun.bat` 启动并重新连接。
- Stop 入口关闭 SSH 服务并取消其自动启动；已发起的后台任务需单独停止。再次 Enable 恢复。

## 范围

支持命令行工具和脚本，未接入剪映/Premiere GUI 自动化。GPU 加速要使用对应编码器/渲染器；不会把所有任务自动变成 GPU 任务。
不实现 Mac 版 tmux、钥匙串、`--shim` 或 skill 同步接口。
安装时会更新桌面容器挂载，浏览器短暂断开后可重连。宿主机磁盘上的项目不迁移；旧的 Docker 占位卷不删除。

视频和 Blender 协作步骤见 [Windows 视频工作流](../../docs/windows-video-workflow.md)。
