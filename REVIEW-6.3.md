共 6 处，按严重程度排列。公共 API 均满足 iOS 15 部署目标，未发现不兼容调用。

1. **Views/LCGuoStoreView.swift** 安装按钮：先 `post(InstallAppNotification)` 再切到 `.apps`。如果接收方是 `LCAppListView` 里的 `.onReceive`，apps 页尚未实例化就没订阅，通知直接丢失，表现为点安装无反应。修法：先 `sharedModel.selectedTab = .apps`，延迟一拍（`Task { try? await Task.sleep(...) }`）再 post；或把监听上移到 App 根视图或 SharedModel，保证全程在线。

2. **Views/LCGuoStoreView.swift** 按钮叠了两个 `buttonStyle`：外层 `.borderless` 覆盖内层 `.borderedProminent`，强调样式实际不生效。修法：删掉 `.borderless`（行内只有一个按钮，不需要它）。

3. **Views/LCGuoStoreView.swift** `load()` 不校验响应：GitHub 403 限流/404 返回的是 JSON 对象，`as? [[String: Any]] ?? []` 把它吞成空数组，页面显示“暂无可安装的 IPA”，用户无法判断是仓库错还是被限流。修法：检查 `(response as? HTTPURLResponse)?.statusCode`，非 200 时解析 `message` 写入 `errorText`。另外 `.task`、`refreshable`、添加仓库可能并发进入 `load()`，`loading` 与 `items` 会互相覆盖，加请求序号或串行化。

4. **Views/AppList/LCAppBanner/LCAppBannerViewController.swift** `createClone()`：`model.appInfo.bundleIdentifier()!` 强解包，遇到非标准 .app 会直接崩溃；`Int.random(in: 0..<keychainAccessGroupCount)` 可能抽到原容器已占用的 keychain group，造成钥匙串凭证串用；名称取 `uiContainers.count`，删除容器后会重名。修法：`guard let bundleId`，否则报错；从未占用的 group 中选（遍历现有容器取差集）；名称加时间或 UUID 后缀。

5. **同上文件** `createAppClipDirect()`：动作被无条件插到菜单最前，共享模式或未选容器时也会出现，此时 `uiSelectedContainer?.folderName` 为 nil，WebClip 配置会缺失容器信息或走异常路径。修法：把该 UIAction 移到 `!model.uiIsShared, model.uiSelectedContainer != nil` 判断之内（或函数内 `guard`），并复用现有生成、安装流程。

6. **Views/LCTabView.swift** 删掉了 sources、tweaks 两个页签，但 `LCTabIdentifier` 仍保留 `.sources`、`.tweaks`。只要 `selectedTab` 默认值仍是 `.sources`，或别处还有 `selectedTab = .sources/.tweaks`，TabView 找不到匹配 tag，会整块空白且无法切回。修法：默认值改为 `.apps`，全局把赋值改到 `.store` 或 `.apps`，或保留两个隐藏占位视图。

顺带一行：`createClone` 只改了内存里的 `uiContainers` 和 `appInfo.containers`，未见落盘与保存调用，需要确认走的是现有新增容器所需的同一套持久化路径，否则重启后分身丢失。