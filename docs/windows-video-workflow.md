# 容器里的 Agent 使用 Windows Blender / Three.js

容器负责读参考素材、拆解镜头、写代码和检查结果。HostRun 调用 Windows 已安装的
Blender / Node.js / FFmpeg；共享目录存素材、脚本、工程和成品。
Blender 不需要安装在容器里。GPU 是由 Windows Blender 或浏览器渲染器使用，需选择对应后端。

## 接通一次

1. 启动 Docker Desktop 和 GoldCage。
2. 双击 `windows/enable-hostrun.bat`。自动识别 Windows 已安装的 Blender（含注册的 Steam 安装）。
3. 用 `windows/check-hostrun.bat` 检查，输出中的 `blender` 应指向本机可执行文件。
4. 在容器的 ChatGPT Agent / Codex 或 Claude Code 中新建会话，使其加载 HostRun 使用说明。

只对话的 ChatGPT / Claude 网页会话不会凭空获得命令执行能力；要使用有终端/工具执行能力的
Agent 模式或 Claude Code。第一次测试应让它运行 `hostrun --check`，而不是仅口头确认。

本机工具检测不到时可指定：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\windows\hostrun-windows\Setup-HostRun.ps1 -BlenderExe 'D:\Apps\Blender\blender.exe'
```

共享目录由 `.env` 的 `CODE_DIR` 指定；容器内固定是 `/workspace/code`。
当前机器可以沿用已经建立的 `E:\GoldCage-Workspace`。重建此 Fork 镜像后，
之前授权且存于 `/config` 的 Windows 客户端会自动恢复入口；新机器仍需运行 Enable 授权。

## 每个视频一个目录

```text
my-video/
  reference.mp4
  assets/
  scene.py
  output/
```

Agent 先用本机 FFmpeg 抽取参考帧，再通过自己可用的图像查看工具分析构图、物体、相机和时间线。
视频语音的转写需要另接转写工具。先做低分辨率关键帧供你确认，再渲染长视频。

在容器共享目录执行的命令示例：

```bash
cd /workspace/code/my-video
hostrun ffmpeg -i reference.mp4 -vf fps=1 output/reference_%03d.jpg
hostrun blender --background --python scene.py
```

`scene.py` 通过 Blender Python API 建模、设材质、相机、关键帧和渲染。Windows 执行脚本时，
脚本内部应使用 `Path(__file__).resolve().parent` 寻找素材和输出，不写 `/workspace/code` 绝对路径。
HostRun 会换算命令参数里的共享路径，但不会重写脚本源码里的路径。

较长渲染放后台，任务名用未使用过的英文/数字名称：

```bash
hostrun -d render-001 blender --background --python scene.py
hostrun --wait render-001 -T 30
hostrun --log render-001
hostrun ffmpeg -framerate 24 -i output/frame_%04d.png -an -c:v h264_nvenc -pix_fmt yuv420p output/final.mp4
```

帧率以脚本实际设置为准。`--wait` 返回 124 仅表示还没完成，不要立即重跑。
你可以在 Windows Blender 手动打开生成的 `.blend` 检查细节。
HostRun 默认使用后台 Blender，不会替你点击已经打开的 Blender 窗口；实时交互式控制需另接 Blender MCP。

## 最小验证例子

把仓库 `tools/blender-hostrun-demo.py` 复制到一个共享子目录，在该子目录运行：

```bash
hostrun blender --background --python blender-hostrun-demo.py -- --gpu
hostrun ffmpeg -framerate 8 -i output/frame_%04d.png -an -c:v h264_nvenc -pix_fmt yuv420p output/demo.mp4
```

脚本生成 8 帧无声旋转立方体、`scene.blend` 和实际渲染设备报告 `report.json`。
`--gpu` 要求 NVIDIA OptiX 可用；其他显卡或仅 CPU 测试可省略它。

## Three.js

Agent 仍在共享目录里写 JS/HTML；通过 `hostrun node ...` 在 Windows 装依赖、启动项目或运行采帧脚本。
Three.js 需要本机浏览器/WebGL 渲染，视频导出需要浏览器采帧或项目自身的导出器，
再交给 FFmpeg 编码。FFmpeg 不能直接把 Three.js 源码变成画面。
启动服务、截帧和导出都应使用同一个 Windows 项目环境，不混用 Linux 的 node_modules。

## 可以直接交给 Agent 的任务说明

> 素材在 `/workspace/code/my-video`。请先运行 `hostrun --check` 确认 Windows 工具。
> 用本机 FFmpeg 抽取参考视频的关键帧，分析镜头节奏、构图和运动，再写 Blender Python 脚本。
> 在容器修改文件，通过 `hostrun blender` 在 Windows 建模和渲染，不在容器安装 Blender。
> 先输出三张低分辨率关键帧供我检查，再用本机 GPU 渲染，FFmpeg 合成无声预览。
> 工程、脚本和成品全部放这个共享目录，保留任务日志。
