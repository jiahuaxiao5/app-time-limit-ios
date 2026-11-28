# 应用限时 · iPhone 版

适用于 iOS 17.4 及以上的 iPhone。打开 `AppTimeLimit.xcodeproj` 即可查看主应用和四个屏幕使用时间扩展。工程使用系统框架，已包含共享构建方案与原版时钟图标。

## 在 iPhone 上使用

1. 安装后打开「应用限时」，点「授权屏幕使用时间」，按系统提示为当前 iPhone 授权。允许发送通知后可以收到运行状态、即将超时和额度用完提醒。通知开关独立于拦截。
2. 在「限额」点「添加应用限额」。在系统选择器里展开分类，逐个勾选具体应用。可以同时选多个，各自独立计时。输入每天 1–1440 分钟并保存。系统会把监测周期内今天已使用的时间计入额度。单独编辑一个应用时，还可以给它填写用于通知的名称。
3. 「今天」显示当前 iPhone 有使用记录的应用，按当天使用时长从高到低排列。「已设限」可以只看受限应用。完整活动数据由苹果的报告扩展显示。系统选择器也可以搜索应用。
4. 额度用完时，系统遮挡该应用。当日再次打开，仍显示拦截页。「离开应用」会请系统关闭当前应用。要提前恢复使用，在「应用限时 → 限额」修改或取消相应规则。
5. 新的一天按手机本地日期恢复额度。设备锁屏过夜时，系统可能在下次使用手机时才送达换日回调。监测由系统调度，主应用可以关闭。个人授权可以在系统设置中撤销。

提前提醒的阈值为每日额度的四分之一，最长提前一分钟。例如，限额为 1 分钟时在累计使用 45 秒后请求提醒。实际送达时间取决于系统回调和通知设置。运行状态显示在首页，规则数量变更时也会更新一条普通本地通知。当前实现支持同时为 50 个应用设限，与系统单个屏蔽列表的容量一致。[Apple 的屏蔽列表说明](https://developer.apple.com/documentation/managedsettings/shieldsettings/applications-swift.property)

## 签名与安装

Windows 可以保存、解压和修改源码。要生成能装进 iPhone 的版本，需要可运行 Xcode 的 Mac 和具有相应能力的 Apple Developer Program 团队。

1. 在 Mac 上解压整个工程包，用自带 iOS 17.4 或更新 SDK 的 Xcode 打开 `AppTimeLimit.xcodeproj`。连接真机时，Xcode 还需要支持该手机的系统版本。
2. 在 `Config/Signing.xcconfig` 填写团队 ID，并把 `LIMIT_BUNDLE_BASE` 改为团队自己的唯一标识。主应用、四个扩展和共享组都会根据这一处配置派生标识。
3. 为下表中的 App ID 启用 Family Controls。创建 `group.<基础标识>`，把它分配给主应用和监测扩展。工程已声明相应 entitlement。用 Xcode 的自动签名生成开发描述文件。[Apple 的能力配置说明](https://developer.apple.com/documentation/xcode/configuring-family-controls)

| 目标 | Bundle ID | App Group |
| --- | --- | --- |
| AppTimeLimit | `<基础标识>` | 需要 |
| TimeLimitMonitor | `<基础标识>.monitor` | 需要 |
| TimeLimitReport | `<基础标识>.report` | 无 |
| TimeLimitShield | `<基础标识>.shield` | 无 |
| TimeLimitAction | `<基础标识>.shieldaction` | 无 |

4. 在 Xcode 选择 `AppTimeLimit` 方案和已配对的 iPhone，按 Run。若手机提示开启「开发者模式」，按手机的提示完成。
5. 通过 TestFlight 或 App Store 分发前，团队账户持有人需为主应用和四个扩展分别申请 Family Controls 分发权限，并使用包含该能力的描述文件归档。[Apple 的分发权限申请说明](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement)

## 云端构建

默认分支的提交会触发 GitHub Actions 的 `iPhone build`。也可以从 Actions 页面手动运行。工作流使用公开仓库的标准 `macos-26` 构建机，先运行每日限额的回归用例，再用 Xcode 编译 iPhone 模拟器版和未签名的真机 Release 版，并检查四个扩展是否随主应用打包。

成功运行后，`AppTimeLimit-iPhone-Simulator` 提供模拟器用的 App 和启动截图，`AppTimeLimit-iPhone-unsigned` 提供为实体 iPhone 编译的未签名 Release App。两者均可在构建页面的 Artifacts 区域下载。安装到实体 iPhone 需要上节所列的开发者签名。[云端构建记录](https://github.com/jiahuaxiao5/app-time-limit-ios/actions/workflows/ios.yml)

## 验证

在 Mac 的工程目录运行 `sh verify.command`，会运行每日额度、重复回调、旧规则事件、注册失败回滚、重开和跨日恢复的回归用例，再编译模拟器版本。真机可选一个今天尚未用过的应用，设为 1 分钟，观察提前提醒与到期遮挡。分别从主屏幕和多任务界面重开，再关闭本工具的通知复测。最后取消该应用的限额，检查它是否恢复使用。
