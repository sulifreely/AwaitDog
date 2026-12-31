# AwaitDog 设计文档

- 日期：2026-12-31
- 平台：macOS 26（Swift 6.3，部署目标 macOS 13+）
- 位置：源码 `AwaitDog/`（当前工作区根目录下），成品安装到 `/Applications/AwaitDog.app`

## 目标

一个参考 RunCat 的迷你菜单栏 App：常驻顶部菜单栏，用动画小狗随 CPU 负载变速奔跑表示
「正在防休眠保活」，同时可由 CLI 参数与 URL Scheme 精确控制，方便用户与 AI 脚本调用。

## 方案（已选 A）

单 Swift Package、两个可执行文件、零第三方依赖、纯原生 Swift/AppKit：

- `AwaitDog`：GUI 主程序，打包为 `AwaitDog.app`（`LSUIElement=true`，无 Dock 图标）。
- `awaitdog`：CLI 客户端，安装到 PATH 中的 bin 目录。
- `AwaitDogCore`：共享静态库，定义指令/状态协议、时长解析、CPU→动画间隔映射。

### 防休眠机制

直接用 IOKit 电源断言（不派生 caffeinate 子进程，进程退出系统自动释放）：

- `PreventUserIdleSystemSleep`（模式含 system 时）
- `PreventUserIdleDisplaySleep`（模式含 display 时）

创建：`IOPMAssertionCreateWithName(type, kIOPMAssertionLevelOn, "AwaitDog 正在为 AI 工作保活", &id)`
释放：`IOPMAssertionRelease(id)`。关闭保活、定时到期、退出 App 时一律释放。
注：与上一轮临时 caffeinate 无关，其互斥处理见交付步骤（安装后停掉旧进程）。

### RunCat 式动画

- `NSStatusItem` 模板图标（26×18pt），矢量绘制：5 帧奔跑狗（一对角步态：近前腿与远后腿同相）
  + 1 帧睡觉狗（趴卧 + Zzz）。模板图自动适配深/浅色菜单栏。
- CPU 采样：每 1 秒 `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` 计算占用百分比。
- 帧间隔映射：`interval = clamp(0.34 - cpu% * 0.0028, 0.06, 0.34)` 秒
  （0% ≈ 0.34s 慢走，100% ≈ 0.06s 疾跑）。
- 保活中：奔跑动画；未保活：静态睡觉帧。菜单项与 tooltip 显示状态/剩余时间/CPU%。

### 菜单栏菜单

点击图标弹出：状态标题（保活中·剩余 1:59:12 / 未保活）、CPU%、开启保活（∞）、
30 分钟、2 小时、关闭保活、保活模式子菜单（系统+显示器 / 仅系统 / 仅显示器，勾选态）、退出。

### IPC：Unix Domain Socket

- 路径：`/tmp/awaitdog-<uid>.sock`（权限 0600）。行分隔 JSON：请求一行、响应一行。
- 服务端（App 内）：BSD socket + listen + DispatchSource 接受连接；单实例检测：
  启动时若已有活连接则新实例自退，残留 stale socket 文件先 unlink 再 bind。
- 客户端（CLI）：连不上 → 用 `open /Applications/AwaitDog.app` 拉起 App → 轮询重试约 2 秒。

### 指令协议（AwaitDogCore）

请求 `AwakeCommand`：`command` ∈ {on, off, toggle, status, quit, ping}；
`durationSeconds: Int?`（nil = ∞）；`mode` ∈ {both, systemOnly, displayOnly}。
响应 `AwakeStatus`：`ok, active, mode, remainingSeconds, cpuPercent, version, message, statusText`。

### CLI 语法

```
awaitdog on [--for <时长>] [--display-only|--system-only]   # --for 支持 2h/30m/90s/3600/1h30m/1.5h
awaitdog off | toggle | quit | status [--json] | --version | --help
awaitdog            # 无参数 = 拉起 App 并打印状态
```
退出码：成功 0，失败 1，用法错误 2。`status --json` 输出单行紧凑 JSON。

### URL Scheme

`awaitdog://on?duration=2h`、`awaitdog://off`、`awaitdog://toggle`、`awaitdog://quit`
（`duration` 用同一时长解析；`mode=display|system` 可选）。在 App 内经
`application(_:openURLs:)` 转成与 CLI 相同的指令执行。

### 构建与安装（build.sh）

`swift build -c release` → 组装 `AwaitDog.app/Contents/{MacOS,Resources}` 并写入 `Info.plist`
（Bundle ID `com.yanguangjie.awaitdog`、URL Types 注册 `awaitdog`）→ `codesign --force --deep -s -`
→ 复制到 `/Applications`；CLI 复制到第一个可写的 PATH bin 目录
（`/opt/homebrew/bin` → `/usr/local/bin` → `~/.local/bin`）。

## 非目标（YAGNI）

开机自启、以管理员身份执行 `pmset disablesleep`、合盖不睡、网络保活、定时计划任务、
多语言（界面中文）。这些都不在本版范围。

## 测试策略

- 单元测试（XCTest / Swift Testing）：时长解析、CPU 映射边界、指令/状态 JSON 编解码。
- 集成冒烟：启动 App 后依次 `status --json` → `on --for 5s` → 状态含剩余时长 →
  等待到期自停 → `on` → `pmset -g assertions` 可见本 App 断言 → `off` → `quit` 进程退出。
- 视觉检查：环境变量 `AWAITDOG_EXPORT_FRAMES=<dir>` 导出 6 张狗帧 PNG 目检。
