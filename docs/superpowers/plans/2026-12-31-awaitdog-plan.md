# AwaitDog Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 开发参考 RunCat 的菜单栏常驻 App：动画小狗随 CPU 变速奔跑表示保活中，IOKit 防休眠，可由 CLI(`awaitdog`) 与 `awaitdog://` URL 参数控制。

**Architecture:** 单 Swift Package 三个 target：`AwaitDogCore`（协议/时长解析/CPU 映射）、`AwaitDog`（AppKit GUI：NSStatusItem + IOKit 断言 + BSD Unix Socket 服务端）、`awaitdog`（CLI 客户端，连不上则 `open` 拉起 App）。`build.sh` 组装 `.app`、写 Info.plist、ad-hoc 签名并安装。

**Tech Stack:** Swift 6.3 / SwiftPM、AppKit、IOKit.pwr_mgt、Mach（host_processor_info）、BSD sockets；测试为自包含断言运行器 `AwaitDogCoreTests`（本机仅 CLT 而无 XCTest，`swift run AwaitDogCoreTests`，失败返回非 0）

## Global Constraints

- 部署目标 macOS 13+，零第三方依赖，只用系统框架。
- Bundle ID `com.yanguangjie.awaitdog`；App `LSUIElement=true` 无 Dock 图标。
- Socket 路径 `/tmp/awaitdog-<uid>.sock`，权限 0600；行分隔 JSON。
- 时长语法：`2h` `30m` `90s` `3600` `1h30m` `1.5h`；帧间隔 `clamp(0.34 - cpu*0.0028, 0.06, 0.34)`。
- 工作区非 git 仓库，各任务以「构建+测试通过」代替提交检查点。

---

### Task 1: AwaitDogCore 协议层（TDD）

**Files:**
- Create: `AwaitDog/Package.swift`
- Create: `AwaitDog/Sources/AwaitDogCore/AwakeCore.swift`
- Test: `AwaitDog/Tests/AwaitDogTests/AwaitDogTests.swift`

**Interfaces:**
- Produces: `DurationParser.parse(_:) -> TimeInterval?`、`CPUSpeed.frameInterval(cpuPercent:) -> TimeInterval`、`AwakeCommand`/`AwakeStatus`/`AwakeMode`（Codable）、`socketPath(uid:)`。

- [ ] Step 1: 写失败测试（时长解析 6 例 + 1 例非法、CPU 映射三点、JSON 往返）
- [ ] Step 2: `swift run AwaitDogCoreTests` 确认失败（类型不存在）
- [ ] Step 3: 实现 `AwakeCore.swift`
- [ ] Step 4: `swift run AwaitDogCoreTests` 确认全绿

### Task 2: GUI App（PowerAssertion/CPUMonitor/Cat动画/IPC/Menu/URL）

**Files:**
- Create: `AwaitDog/Sources/AwaitDog/PowerAssertionManager.swift`
- Create: `AwaitDog/Sources/AwaitDog/CPUMonitor.swift`
- Create: `AwaitDog/Sources/AwaitDog/DogImageFactory.swift`
- Create: `AwaitDog/Sources/AwaitDog/IPCServer.swift`
- Create: `AwaitDog/Sources/AwaitDog/StatusItemController.swift`
- Create: `AwaitDog/Sources/AwaitDog/main.swift`

**Interfaces:**
- Consumes: Task 1 的 `AwakeCommand/AwakeStatus/AwakeMode/DurationParser/CPUSpeed/socketPath`
- Produces: 可执行文件 `AwaitDog`；行为：启动即常驻菜单栏（默认未保活、狗睡觉），
  响应 socket 指令与 `awaitdog://` URL；`AWAITDOG_EXPORT_FRAMES=<dir>` 时导出狗帧 PNG。

- [ ] Step 1: 实现各文件（IOKit 断言成对创建/释放、1s CPU 定时器、5 帧对角步态 + 睡觉帧、
      BSD socket 服务端支持单实例、菜单构建、URL→指令转换）
- [ ] Step 2: 与 Task 1 一起 `swift build` 通过（CLI target 先用空壳占位）

### Task 3: awaitdog CLI

**Files:**
- Create: `AwaitDog/Sources/awaitdog/main.swift`

**Interfaces:**
- Consumes: Task 1 协议与 `socketPath`；通过 socket 发一行 JSON、读一行响应。
- Produces: 命令 `on/off/toggle/status/quit/--version/--help`，退出码 0/1/2。

- [ ] Step 1: 实现参数解析（`--for/--duration`、`--display-only`、`--system-only`、`--json`、`--for=2h` 形式）
- [ ] Step 2: 连不上时 `open` 拉起 `/Applications/AwaitDog.app`（备选：`open -a AwaitDog`），轮询重试 ≤2s
- [ ] Step 3: `swift build -c release` 通过

### Task 4: 打包安装脚本与安装

**Files:**
- Create: `AwaitDog/build.sh`
- Create: `AwaitDog/README.md`

- [ ] Step 1: 写 build.sh：release 构建 → 组装 `AwaitDog.app`（Info.plist 含 URL Scheme）→ ad-hoc 签名 → 安装到 /Applications → CLI 安装到首个可写 PATH bin
- [ ] Step 2: 运行 `./build.sh`，验证 `/Applications/AwaitDog.app` 与 `awaitdog` 命令可用
- [ ] Step 3: 停掉上一轮临时 caffeinate（`kill 83503`，若仍在）

### Task 5: 集成冒烟与视觉验证

**Files:**
- Test: 无新增文件；用导出帧目检 `DogImageFactory` 输出

- [ ] Step 1: `open /Applications/AwaitDog.app`，`awaitdog status --json` 返回合法 JSON
- [ ] Step 2: `awaitdog on --for 5s` → 状态 active 且剩余秒数递减 → 到期自动停止
- [ ] Step 3: `awaitdog on` → `pmset -g assertions` 含 AwaitDog → `awaitdog off`
- [ ] Step 4: `AWAITDOG_EXPORT_FRAMES=/tmp/frames` 导出帧并目检奔跑/睡觉帧
- [ ] Step 5: `awaitdog quit` 后进程退出、socket 清理
