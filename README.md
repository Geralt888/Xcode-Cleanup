# Xcode 清理助手使用文档

`xcode-cleanup.zsh` 是一个通用的 macOS Xcode 清理脚本，用来清理可再生的 Xcode 缓存和旧模拟器数据。脚本不会自动静默删除数据，所有清理动作都会先询问确认。

## 适用场景

- Xcode 占用大量磁盘空间。
- 旧版本模拟器设备残留很多。
- 真机调试产生了多个 `iOS DeviceSupport` 目录。
- SwiftPM 或 CocoaPods 缓存过大。
- Interface Builder 相关缓存占用空间。

## 不会清理的内容

脚本不会清理系统级 simulator runtime、Metal Toolchain，也不会删除整个 Xcode 用户数据目录。

- 不删除：`/Library/Developer/CoreSimulator`
- 不删除：Metal Toolchain
- 不删除：`~/Library/Developer/Xcode/UserData` 整个目录
- 不删除：快捷键、代码片段、主题、Provisioning Profiles 等个人配置

如果想卸载系统级 simulator runtime，请打开 Xcode：

```text
Xcode > Settings（或 Preferences）> Platforms
```

然后选择不需要的 iOS、tvOS、watchOS 或 visionOS simulator runtime，点击删除或卸载。

如果 Xcode 里出现多个 Metal Toolchain 版本，也请在 Xcode 的 Downloads、Platforms 或对应组件管理界面中手动删除。脚本不会扫描或删除 Metal Toolchain。

## 运行方式

在终端中进入脚本所在目录，然后执行：

```zsh
./xcode-cleanup.zsh
```

如果脚本没有执行权限，先运行：

```zsh
chmod +x xcode-cleanup.zsh
./xcode-cleanup.zsh
```

也可以直接用 `zsh` 执行：

```zsh
zsh xcode-cleanup.zsh
```

运行后脚本会先检查 Xcode 和 Simulator 是否正在运行。如果检测到它们还开着，会提示先关闭，避免缓存文件正在被使用。

提示出现时可以选择：

- 关闭 Xcode/Simulator 后直接回车：重新检查运行状态
- 输入 `c`：强制继续
- 输入 `q`：退出脚本，不清理任何数据

## 脚本会显示什么

启动后会先检查 Xcode 和 Simulator 是否正在运行，然后显示：

- 当前 Developer 目录
- Xcode 版本
- 当前磁盘可用空间
- 各清理候选目录的占用大小

随后脚本会逐项询问是否清理。直接回车表示跳过。

## 清理项目说明

### 旧模拟器设备数据

脚本会通过以下命令检查不可用的模拟器设备：

```zsh
xcrun simctl list devices unavailable
```

如果发现不可用设备，会询问是否执行：

```zsh
xcrun simctl delete unavailable
```

这类设备通常来自已卸载或已不存在的 simulator runtime。脚本不会手动删除 `~/Library/Developer/CoreSimulator/Devices`。

### iOS DeviceSupport

路径：

```text
~/Library/Developer/Xcode/iOS DeviceSupport
```

脚本会列出每个 DeviceSupport 目录的名称、大小、Build 号和修改时间，然后让你选择：

- 输入 `none` 或直接回车：跳过
- 输入单个编号：删除对应目录，例如 `1`
- 输入多个编号：删除多个目录，例如 `1 3`
- 输入 `all`：选择全部目录

选择后脚本会再次确认，确认后才会删除。

DeviceSupport 是真机调试时生成或下载的支持文件。删除后，如果以后再次连接对应系统版本的设备，Xcode 可能重新生成或下载。

如果出现同一设备和同一系统版本的多个目录，例如：

```text
iPhone15,3 27.0 (24A5355q)
iPhone15,3 27.0 (24A5370h)
```

括号里的 `24A5355q`、`24A5370h` 是系统 Build 号。通常 Build 号较早、目录修改时间更早的那一项就是旧的 DeviceSupport。脚本会把这些信息显示出来，方便你选择要删除的编号。

### SwiftPM 缓存

路径：

```text
~/Library/Caches/org.swift.swiftpm
```

确认后会删除 Swift Package Manager 的缓存。之后构建 SwiftPM 项目时，依赖可能需要重新解析或下载。

### CocoaPods Specs 仓库

路径：

```text
~/.cocoapods/repos
```

确认后会删除本地 CocoaPods Specs 仓库。之后运行 `pod install` 或 `pod update` 时，CocoaPods 可能需要重新拉取 specs，首次会比较慢。

### Xcode UserData 中的 IB 缓存

脚本只清理以下两个目录：

```text
~/Library/Developer/Xcode/UserData/IB Support
~/Library/Developer/Xcode/UserData/IB%20Support
```

这两个目录属于 Interface Builder 支持缓存。脚本不会删除整个 `UserData`，以避免影响个人配置。

## 确认规则

所有删除操作都会出现类似提示：

```text
确认删除 SwiftPM 缓存 吗？ [y/N]:
```

只有输入 `y` 或 `yes` 才会执行删除。直接回车、输入 `n` 或其他内容都会跳过。

## 运行结束后的汇总

脚本结束时会显示：

- 清理前磁盘可用空间
- 清理后磁盘可用空间
- 已清理项目
- 已跳过项目
- 失败项目

如果某个目录不存在，脚本会显示 `未发现` 并跳过，不会中断。

## 常见问题

### 提示 simctl 检查失败怎么办？

这通常表示当前终端无法连接 `CoreSimulatorService`，可能是权限、Xcode 状态或模拟器服务异常导致。可以尝试：

```zsh
xcrun simctl list devices unavailable
```

如果这个命令在你的终端里也失败，可以重启 Xcode、Simulator，或重启电脑后再运行脚本。

### 清理后 Xcode 会坏吗？

脚本只清理可再生数据，并且避免删除系统级 runtime 和个人配置。清理后可能出现的主要影响是：首次重新构建、打开 storyboard/xib、连接真机或运行 CocoaPods/SwiftPM 时会慢一些，因为 Xcode 或依赖工具需要重新生成缓存。

### 可以把脚本发给其他 Mac 使用吗？

可以。脚本使用 `HOME` 动态定位用户目录，不依赖当前电脑的用户名或固定路径。目标平台是 macOS，推荐使用系统自带的 `zsh` 运行。
