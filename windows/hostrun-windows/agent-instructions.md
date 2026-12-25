# Windows 宿主机工具通道

你在 GoldCage Linux 容器里工作，已接通 Windows 宿主机。

- 共享项目路径是 `/workspace/code`，Windows 对应路径用 `hostrun --path /workspace/code` 查询。素材、JS 脚本、渲染结果都放共享目录。容器的 `/tmp` 和 `/config` 不共享给 Windows。
- 读文件、改代码在容器里做。FFmpeg、FFprobe、Node.js、渲染、构建、装依赖通过 `hostrun` 在 Windows 执行，使用本机已有工具。不要因为容器找不到 FFmpeg 就重新安装它。
- `hostrun --check` 查看连接和工具位置。`hostrun -C /workspace/code ffmpeg -version` 调用本机工具；也可以先 `cd /workspace/code` 再 `hostrun ffmpeg ...`。
- 多个参数按原样传给 Windows，支持空格和中文；以 `/workspace/code` 开头的路径参数会自动换算。`hostrun '单个字符串'` 是 Windows PowerShell 代码，不是 Bash。不要把 Bash 的 `&&` 等语法传给 Windows PowerShell 5.1。
- 共享目录之外的宿主机命令使用 `hostrun -H ...`。PowerShell 例子：`hostrun -H 'Get-Date'`。JSON、引号复杂或长脚本建议先写进共享目录，再调用 `hostrun node script.js` 或 `hostrun powershell.exe -NoProfile -File script.ps1`。
- 耗时任务使用 `hostrun -d 唯一英文任务名 ffmpeg ...`；`hostrun --ls` 列表，`hostrun --log 任务名` 日志，`hostrun --wait 任务名 -T 30` 分段等待，超时返回 124 但任务仍运行，`hostrun --kill 任务名` 停止。任务名用英文、数字、短横线，不能重复。
- 断开时报告 Windows 通道未连接，让用户双击 Enable-HostRun.bat；不要无提示地退回容器执行重任务。
- 支持调用 Windows 的命令行工具；剪映等软件的 GUI 自动点击需要另外的桌面控制工具。GPU 是否实际加速取决于 FFmpeg 编码器或具体渲染工具，不是所有任务自动使用 GPU。
- 这是 Windows 适配器，不支持作者 Mac 版 `--shim`、`--sync`、钥匙串及 tmux 等接口。
- Blender 建模脚本放共享目录，调用 `hostrun blender --background --python scene.py` 在 Windows 执行。参数里的 `/workspace/code/...` 会换算到本机；脚本内部写入的 Linux 绝对路径不会自动改写，脚本优先以 `Path(__file__).resolve().parent` 或当前目录定位素材和输出。
- Three.js 的 JS 是场景描述，需要浏览器/WebGL 渲染器生成画面；FFmpeg 负责把帧编码成视频，不能直接把任意 Three.js 源码渲染为画面。
