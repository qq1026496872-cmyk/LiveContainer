## 1 偏离判定

总体符合方案，4 项偏离：

1. **安装自动重签未落地**。方案 §3/§7.2 要求并入安装管线，diff 无签名/安装文件改动（仅 `Shared.swift` +1、`LCAppListView.swift` 2 行），该项只有标题承诺。
2. **商城只做了 MVP 的一半**。150 行单文件，方案 §2 的仓库白名单、Token 存 Keychain、ETag 缓存、按 Bundle ID 更新检测均未见。
3. **一键桌面有偏离**：`createAppClipDirect()` 无条件插入菜单首位，方案 §4 要求一级入口但前提是有效容器上下文。
4. **复杂度压低过度**：`createClone` 绕开现有容器创建路径自造，是 6.3 第 4 条与"分身重启丢失"的根因。

`build.yml` 改名 + 新增 `guo-build.yml` 没问题。

## 2 6.3 问题判定

| # | 判定 | 优先级 |
|---|---|---|
| 1 通知丢失 | 真，逻辑成立（接收方在未实例化视图内） | P0 |
| 2 buttonStyle 覆盖 | 真，SwiftUI 样式就近生效，外层覆盖内层 | P1 |
| 3 load() 不校验状态码/并发 | 真，403/404 显示为"暂无可安装"；并发覆盖成立 | P1 |
| 4 createClone 三处 | 真，强解包必崩；钥匙串 group 冲突与重名属实 | P0 |
| 5 createAppClip 无条件出现 | 真，nil folderName 会生成失效 WebClip | P0 |
| 6 页签 tag 失配 | 真，但只在 `selectedTab` 残留 `.sources/.tweaks` 时触发，需核默认值 | P1 |
| 附：持久化 | 真，当前只改内存，重启丢失 | P0 |

## 3 修改指令

**`Views/LCGuoStoreView.swift`**
- 删除外层 `.borderless`，保留 `.borderedProminent`。
- 安装按钮改为：`sharedModel.selectedTab = .apps`，`try? await Task.sleep(nanoseconds: 200_000_000)`，再 `NotificationCenter.default.post(...)`。同时把监听从 `LCAppListView.onReceive` 上移到 App 根视图或 `SharedModel`,长期解耦。
- `load()`：`guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { errorText = (json["message"] as? String) ?? "请求失败 \(statusCode)"; return }`；类内加 `private var loadSeq = 0`，入口 `loadSeq += 1; let seq = loadSeq`，回写前 `guard seq == loadSeq else { return }`。
- 补：请求带 `If-None-Match` + ETag 缓存（304 直接用缓存）；仓库列表与 Token 从 `SharedModel`/Keychain 读取，不再硬编码。

**`Views/AppList/LCAppBanner/LCAppBannerViewController.swift`**
- `createClone()`：`guard let bundleId = model.appInfo.bundleIdentifier() else { 提示并 return }`；钥匙串组改差集选取：遍历 `uiContainers` 收集已用 group 的 Set，随机从剩余集合取；容器名改为 `"\(baseName)-\(Int(Date().timeIntervalSince1970))"` 或 UUID 前 6 位。
- 持久化：不再直接改内存，改调用现有新增容器所用的同一保存入口（读 `createContainer` 现有实现并复用，含 appInfo 落盘）。
- `createAppClipDirect()`：移入 `!model.uiIsShared, let container = model.uiSelectedContainer` 判断内，函数体第一个语句加 `guard let folder = container.folderName else { return }`，WebClip 配置用该 folder。生成/安装复用既有 `createAppClip` 流程。

**`Views/LCTabView.swift`**
- 保留 `LCTabIdentifier.sources/.tweaks` 枚举（方案 §8 要求开关隐藏非删码），确认 `selectedTab` 默认值为 `.apps`、初值处不得取 `.sources`；全局 grep `selectedTab = .sources`、`selectedTab = .tweaks` 全替换为 `.store` 或 `.apps`。TabView 内对这两个枚举用 `if tweaksEnabled` 条件渲染占位，未启用时不生成 tag。

## 4 需补做（方案缺口）

1. 安装管线接入重签：在安装完成、注册应用前加"可执行文件被改写 / entitlements 变化 / 签名无效"判断，命中则强制签一次，结果按 IPA 哈希 + 签名模式缓存；设置加总开关与手动兜底。未做前不得在标题宣称已完成。
2. 商城更新检测：按 Bundle ID 匹配已装应用，比较 `CFBundleShortVersionString` 与 build 号，只提示不覆盖。
3. 补完后跑一次真机回归：新装免进设置即可启动、同版本重装不重签、克隆容器重启后仍在。

先改 P0 五处（1、4、5、附持久化，以及 LCTabView 默认值），再处理 P1 与第 4 节缺口。