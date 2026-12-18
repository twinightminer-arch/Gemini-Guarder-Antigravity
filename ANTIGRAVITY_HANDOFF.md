# Gemini Guarder (Antigravity) — 项目交接与维护文档

> 本文档为 **Gemini Guarder (Antigravity 版本)** 的永久工程交接与维护指南，记录架构设计、目录位置、官方插件注册机制、守护与自动恢复流程、调试手段以及 2026-12-18 接管修复的完整经验。

---

## 一、核心目录与环境信息

| 用途 | 路径 |
| :--- | :--- |
| **正式源码仓库** | `E:\Codex\workspace\Guarder-Antigravity-Injector` |
| **本机安装目录** | `C:\Users\李忠浩\AppData\Local\Programs\GeminiGuarder-Antigravity` |
| **插件数据目录** | `C:\Users\李忠浩\AppData\Local\Guarder-Antigravity` |
| **官方插件注册目录** | `C:\Users\李忠浩\.gemini\config\plugins\gemini-guarder` |
| **Antigravity 宿主目录** | `C:\Users\李忠浩\AppData\Local\Programs\antigravity` (`Antigravity.exe` `2.41.3.0`) |
| **共享壁纸数据目录** | `C:\Users\李忠浩\AppData\Local\GPTDaddy`（Wallpaper Engine 缓存 `catalog-cache.json`、本地导入等） |
| **共享生词本目录** | `C:\Users\李忠浩\Documents\GPT Salad Vocabulary` |
| **Codex 原版参考源码** | `E:\Codex\workspace\GPTs-Gemini-Guarder`（只读参考，禁止跨版本修改） |

---

## 二、整体架构与能力边界

Antigravity 官方插件系统原生支持 `plugin.json`、`skills/`、`rules/`、`hooks.json`、`mcp_config.json` 与 `sidecars/`，但**不提供直接修改宿主全局 CSS、动态视频壁纸层、顶栏采样、划词浮窗及原生桌面窗口停靠的扩展 API**。

因此本插件采用 **“官方插件注册 + 本地伴随守护进程（Companion）”** 协作架构：

1. **官方插件层（`antigravity-plugin/`）**
   - `plugin.json`：声明 `"name": "gemini-guarder"`、`"displayName": "Gemini Guarder"`、`"logo": "assets/logo.png"`（Gemini 四角星图标）。
   - `skills/gemini-guarder/SKILL.md`：向宿主 Agent 说明插件入口（`Alt+Shift+G`）与各标签页能力。
   - `install.ps1` / `uninstall.ps1`：使用 `.guarder-companion` 标记文件安全注册/清理 `%USERPROFILE%\.gemini\config\plugins\gemini-guarder`，并保留用户个人配置、壁纸和生词本。

2. **本地伴随层（`run.mjs` + `cdp.mjs` + `renderer.js`）**
   - **CDP 桥接（`cdp.mjs`）**：读取 `%APPDATA%\Antigravity\DevToolsActivePort`，仅连接 `127.0.0.1` 回环地址上的 Antigravity Hub 页面，通过 `Page.createIsolatedWorld` 创建独立执行上下文 `guarder-antigravity`，绑定 `guarderDockChanged`、`guarderPreviewRequested`、`guarderCaptionChanged`。
   - **媒体服务（`media-server.mjs` + `media-preview.mjs` + `local-imports.mjs`）**：提供带 HMAC token 校验的本地 HTTP Range 流媒体服务，仅允许已注册的 `127.0.0.1` 宿主源跨域访问。
   - **渲染器注入（`renderer.js` + `panel.css`）**：在 Shadow DOM (`#guarder-antigravity-overlay`) 中渲染 48×48 悬浮图标与 5 标签面板（Gemini / 壁纸库 / 生词本 / 主题 / 设置），在 `#root` 注入动态壁纸与主题样式表 (`#guarder-antigravity-wallpaper`)，并通过 `MutationObserver` 实现宿主 DOM 的实时汉化（`dictionary.tsv` + `panel-i18n.cjs`）。
   - **Gemini 原生停靠（`gemini-native.ps1`）**：启动独立 `--user-data-dir` 的 Chrome App 窗口加载 `https://gemini.google.com/`，通过 Win32 `SetWindowLongPtrW` 设置宿主窗口为 Owner 并实时同步坐标，面板关闭或切换标签页时立即隐藏。

---

## 三、插件生命周期与禁用恢复

`run.mjs` 在主循环中读取 `%USERPROFILE%\.gemini\config\config.json` 的 `plugins['gemini-guarder'].enabled` 状态：
- 当用户在 Antigravity **插件管理（Plugins -> Installed）** 中禁用 `Gemini Guarder` 时，`run.mjs` 会在 1 秒内自动执行 `detach()` + `hostDock(null)`：移除 Shadow DOM 面板、壁纸节点、主题样式、还原汉化文本并恢复原生标题栏。
- 当用户重新启用时，`run.mjs` 自动重新挂载全部功能。

---

## 四、守护进程与自动恢复机制

| 组件 | 职责 |
| :--- | :--- |
| **计划任务 `GeminiGuarder-Antigravity`** | 由 `daemon-startup.ps1` 注册；包含 `AtLogOn`（登录触发）和每 1 分钟重复触发器（`MultipleInstances IgnoreNew`，因此任务运行中触发会返回 `0x800710E0 / 2147946720` 属正常去重行为）。 |
| **`daemon-worker.ps1`** | 外层守护循环：若存在独立存活的 `node.exe run.mjs` 则自动收养（`Wait-Process`），否则以 `-WindowStyle Hidden` 启动 `run.mjs` 并记录 `launcher.pid`；`run.mjs` 异常退出后等待 3 秒自动拉起。 |
| **`recover-host.ps1`** | 当检测到 Antigravity 刚启动（7–90 秒内）、无调试端口且非正常重启时，优雅调用 `CloseMainWindow()` 并附带 `--remote-debugging-address=127.0.0.1 --remote-debugging-port=0` 重开一次；超过 90 秒绝不强行关闭用户窗口。 |

---

## 五、2026-12-18 接管修复根因与改动清单

### 根因分析
1. **插件未挂载（`status.json` `attached: false`）**：`cdp.mjs` 的 `isHubTarget()` 严格限制 `url.pathname === '/'`，当 Antigravity 处于对话页（`/c/<id>?project=...`）或插件页（`/customizations`）时被误判为非宿主页面，导致重启或切换后完全失联。
2. **右上角窗口按钮与底部出现 `#8818BC` 紫色色块**：Antigravity `2.41.3.0` 将顶栏 DOM 从 `[data-testid="title-menu-bar"]` 调整为 `[class*="@container/titlebar"]`，将右上角按钮包裹进 `bg-[var(--shell-canvas)]` 容器并新增 `[data-testid="window-controls-reserve"]`，同时对话底部渐变遮罩移除了 `--overview-panel-reserve` 属性。旧选择器全部失效，导致宿主主题色 `--background: #8818BC` 穿透显示。
3. **官方插件列表缺少图标与禁用联动**：`antigravity-plugin/plugin.json` 缺少 `logo` 字段，且 `run.mjs` 未监听宿主插件启用/禁用状态。
4. **SPA 路由切换导致连接重建**：`run.mjs` 将同一 `target.id` 的 URL 变化视为窗口关闭，导致每次切换对话都重连 WebSocket 并短暂隐藏停靠窗口。

### 修改文件清单
- `cdp.mjs`：放开 Hub SPA 路由匹配（排除 `/login`、`/oauth`、`/auth`），`setCaption` 兼容 `[class*="@container/titlebar"]`。
- `renderer.js`：更新 `titlebarSelector`、隐藏 `[data-testid="window-controls-reserve"]` 与 `bg-[var(--shell-canvas)]` 背景、修复底部渐变遮罩选择器、透明化 `.agy-inset-shell > .flex-1.min-h-0.flex.flex-col`。
- `run.mjs`：新增 `isPluginEnabled()` 联动禁用恢复；同 `target.id` 的 SPA 导航直接更新 `session.url` 不重建连接。
- `antigravity-plugin/plugin.json` & `antigravity-plugin/assets/logo.png`：配置 Gemini 四角星图标。
- `install.ps1` & `uninstall.ps1`：同步安装与清理 `assets/logo.png`。
- `tests/update-recovery.test.mjs`：补充 Hub SPA 路由与 `/auth` 拦截单测。

---

## 六、常用调试与验收命令

```powershell
# 1. 验证词典格式
node E:\Codex\workspace\Guarder-Antigravity-Injector\dictionary.mjs --validate

# 2. 运行自动化单测与 PowerShell 测试
node --test E:\Codex\workspace\Guarder-Antigravity-Injector\tests\update-recovery.test.mjs
powershell -NoProfile -ExecutionPolicy Bypass -File E:\Codex\workspace\Guarder-Antigravity-Injector\tests\recovery.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File E:\Codex\workspace\Guarder-Antigravity-Injector\tests\docking.tests.ps1

# 3. 实时附着与界面验收
node C:\Users\李忠浩\AppData\Local\Programs\GeminiGuarder-Antigravity\run.mjs --verify
node E:\Codex\workspace\Guarder-Antigravity-Injector\verify-live.mjs

# 4. 查看守护日志与运行状态
Get-Content C:\Users\李忠浩\AppData\Local\Guarder-Antigravity\status.json
Get-Content C:\Users\李忠浩\AppData\Local\Guarder-Antigravity\runner-error.log -Tail 30
```
