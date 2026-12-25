<p align="center">
  <img src="assets/小狗形象预览-扁平手绘-v2.png" width="152" alt="闭着眼睛、垂着耳朵的 pupu">
</p>

<h1 align="center">pupu 键盘侠</h1>

<p align="center"><strong>简体中文</strong> · <a href="README.en.md">English</a></p>

<p align="center">你敲键盘，pupu 跟着敲。你放音乐，它戴上耳机。还有一件事，别忘了交作业。</p>

<p align="center">macOS 14+ · Apple Silicon · Swift · AppKit · SwiftUI</p>

[从源码运行](#build) · [键盘监控源码](#keyboard) · [动画原理](#motion) · [替换形象](#customize)

<a id="build"></a>

## 从源码运行

需要一台运行 **macOS 14.0 或更高版本的 Apple Silicon Mac**。构建脚本使用 Swift 编译器和 macOS 自带工具，无需安装第三方依赖。

1. 如果还没有安装 Xcode 命令行工具，在终端执行 `xcode-select --install`，等待安装完成。
2. 克隆仓库，或从 GitHub 的 **Code → Download ZIP** 下载并解压。打开终端，进入包含 `build.sh` 的仓库根目录。
3. 如果 pupu 已在运行，先从菜单栏爪印选择「退出 pupu键盘侠」。然后执行以下命令。

   ```sh
   bash build.sh && open "./pupu键盘侠.app"
   ```

构建成功后，仓库根目录会生成 `pupu键盘侠.app`。再次构建会替换这里的旧版。如果你把 App 复制到了「应用程序」，更新时也要替换那份副本。

**第一次试敲**时，点击菜单栏爪印，选择「试敲按键…」。让试敲窗口保持在前台，按几下 A 和 P，看看左右爪的动作。这个测试无需输入监控权限。想让 pupu 在其他应用里也跟着打字，再选择「启用输入监控…」，按系统提示授权并重新打开 App。

## 它会做什么？

pupu 是一只住在 Mac 桌面上的小狗。把它拖到屏幕一角，打开「鼠标穿透」，就可以直接点到它身后的窗口。想挪个位置时，先从菜单栏的爪印里关掉穿透。

- **陪你打字**。按下不同的键，pupu 会伸出左爪或右爪，敲向小键盘上的对应位置。打得快时，耳朵会跟着晃，脸颊也会慢慢变红。
- **陪你听歌**。检测到播放时，pupu 会戴上耳机，身边飘起音符。安静下来后，耳机和音符会淡出。
- **陪你赶 DDL**。点开小狗旁的提醒图标，按日期查看日程和待办。做完一项，点亮右侧的薄荷绿狗头。再点一下就能撤销。

## 使用 DDL 提醒

在爪印菜单里开启「DDL 提醒 · 日历」或「DDL 提醒 · 提醒事项」，也可以同时开启两项。

- **显示范围**包括今天和接下来的七天。有日历事件，或有到期日期落在这段时间内的未完成提醒事项时，小狗旁才会出现提醒图标。
- **狗头按键**只标记本机面板里的完成状态，重启后仍会保留。它不会改写系统日历或提醒事项，也不会取消当天的通知。
- **通知**只针对当天的项目。点按通知可打开对应的系统应用。通知正文可能包含时间和标题，可以在 macOS 通知设置里调整预览方式。

## 权限与隐私

| 功能 | 所需权限 | pupu 如何使用 |
| --- | --- | --- |
| 跨应用敲键动画 | 输入监控 | 读取按键编码和长按重复状态来驱动动画，不保存输入内容。 |
| 耳机与音符动画 | macOS 14.2 及以上使用系统音频录制权限 | 即时判断系统输出是否有声，不保存音频。视频等其他声音也能触发动画。 |
| 较早系统的音乐响应 | macOS 14.0–14.1 使用自动化权限 | 仅查询 Apple「音乐」App 的播放状态。 |
| DDL 列表 | 日历、提醒事项，可分别授权 | 通过 EventKit 读取所选来源。系统会请求完全访问，当前代码只读取数据。 |
| 当天提醒 | 通知 | 在本机显示提醒，并记住近期已发送的项目，避免重复通知。 |

pupu 无需账号。窗口位置、功能开关、完成标记和通知去重记录保存在本机。完成标记使用经过哈希处理的项目标识和日期，不保存任务标题。

## 常见问题

### 试敲窗口里能动，切到其他应用就不动了？

先看爪印菜单是否显示「输入监控已启用」。如果刚重新构建过，脚本使用的本地临时签名可能发生变化，原有授权可能不再适用。即使系统开关仍然亮着，也可以按下面的步骤重新授权。

1. 退出 pupu，打开「系统设置 → 隐私与安全性 → 输入监控」。
2. 选中「pupu键盘侠」，点减号移除这一条记录。
3. 点加号，选择你实际运行的那份 `pupu键盘侠.app`，打开开关。如果系统提示，选择「退出并重新打开」。
4. 如果 pupu 尚未运行，打开刚才授权的那份 App。在其他应用的普通文本框里试敲几个字母。

也可以在终端运行 `/usr/bin/tccutil reset ListenEvent local.pupu.keyboarddog`，单独重置 pupu 的输入监控授权，再打开 App 重新授权。

### 找不到小狗，或者拖不动？

点击菜单栏爪印，选择「重置位置」把小狗带回屏幕。如果无法拖动，检查「鼠标穿透」是否开启。

<a id="keyboard"></a>

## 键盘监控与参考源码

**键盘交互参考仓库** — [ayangweb/BongoCat](https://github.com/ayangweb/BongoCat) · [v2.4.1 (47a73ed)](https://github.com/ayangweb/BongoCat/commit/47a73ed1765b13fdd674ec356d51b5b16a6b5a5b)

pupu 的桌面悬浮和随敲击响应的交互参考了 BongoCat。下表按事件传递顺序列出 pupu 使用 AppKit 和 Core Graphics 实现的 Swift 源码。构建时无需安装 BongoCat。

想单独研究键盘响应，可以沿下面的顺序读。先在菜单栏打开「试敲按键…」，用 A 和 P 测左右爪，再切到别的应用测试全局监听。这两次测试共用同一套动画代码。

| 环节 | 源码入口 | 关键行为 |
| --- | --- | --- |
| 当前应用内试敲 | [App.swift](Sources/App.swift#L56-L66) | `NSEvent.addLocalMonitorForEvents` 接收本应用的按键，处理完后原样返回事件。 |
| 其他应用中打字 | [KeyboardMonitor.swift](Sources/KeyboardMonitor.swift#L17-L59) | 先用 `CGPreflightListenEventAccess()` 检查授权，再建立只监听 `keyDown` 的 `.listenOnly` 事件监听器，排除交给本应用处理的按键。 |
| 两路事件汇合 | [App.swift](Sources/App.swift#L342-L345) | 两路都把物理键码和长按重复标志交给 `animatePress`。动画不需要知道输入法最终生成了什么文字。 |
| 选择键位与爪子 | [PetKeyboard.swift](Sources/PetKeyboard.swift) | 将键码映射到键帽矩形和左右爪。小键盘上的 Q 和数字 1 共用一个位置，P 和数字 0 也共用一个位置。 |
| 触发动作 | [PetView.swift](Sources/PetView.swift) 的 `press` | 调用对应爪子的 `press`，同时触发耳朵和腮红。空格键没有固定分配，沿用上一次敲击的爪子。 |

如果试敲窗口里有动作，切换应用后却没反应，优先检查输入监控授权。如果只有某个键落点不对，先查 `PetKeyboard` 的键位绑定和 `Key.contact(for:)`。

<a id="motion"></a>

## 一张 PNG 如何动起来

**一张透明 PNG，能让一只小狗敲多少个键？** pupu 用同一张原画完成抬爪、伸手、敲击、晃耳朵和身体侧倾。按键决定爪子要去哪里，Swift 和 Core Graphics 负责算出并画出中间的每一帧。

打开[小狗原画](assets/小狗形象预览-扁平手绘-v2.png)，你会看到一只两爪垂在身前的小狗。图里没有键盘，也没有第二套动作。这里的「单张 PNG」指角色本体。键盘和腮红由代码绘制，耳机、音符和提醒图标有各自的素材。

最容易露馅的是抬爪的瞬间。如果直接把裁出来的左爪往前移，原图上还留着一只左爪。如果把原来的爪子擦掉，肚子又会缺一块。pupu 在加载原画时就准备好这时需要的底图。

```mermaid
flowchart TD
    A["角色原画"] --> B["按颜色分离两耳"]
    A --> C["沿轮廓裁出双爪"]
    B --> D["去耳底图"]
    C --> E["生成爪下的身体补片"]
    D --> F["缓存左爪、右爪、双爪移开后的底图"]
    E --> F
    B --> G["绕耳根摆动"]
    C --> H["伸展前臂，保留爪尖"]
    F --> I["按当前动作选择底图"]
    G --> J["合成当前帧"]
    I --> J
    H --> J
```

### 加载时拆层，移动时补底

- **耳朵**。[EarArtwork.swift](Sources/EarArtwork.swift) 在左右两个矩形内筛选棕色像素，复制到独立耳朵图层，同时把底图对应位置清空。这样旋转耳朵时，旁边浅色的脸颊能留在原处。
- **爪子**。[PawArtwork.swift](Sources/PawArtwork.swift) 的 `outline(mirrored:)` 用贝塞尔曲线描出左爪，再镜像得到右爪轮廓。肩部用渐变淡出，避免活动时出现一道硬切线。
- **身体**。`makeUndercoat` 从身体附近采样纹理，结合下巴轮廓和边缘渐变补出被爪子遮挡的部分。[PetView.swift](Sources/PetView.swift) 缓存三张补好的底图。只有左爪伸出时就用去掉左爪的那张，双爪同时伸出时换用去掉双爪的那张。

### 按下一个键，如何画出连续动作

假设 pupu 的左爪刚敲完 A，还没收回，你又按下了 G。[PawMotion.swift](Sources/PawMotion.swift) 会先调用 `pose(at: now)` 取出此刻的姿势，从半空中直接转向 G。连打时，爪子不必每次都跳回原点。

1. **抬爪**。根据当前爪尖到目标键的距离，伸爪用时约 46–88 毫秒。横向移动越远，弧线抬得越高。下面是 `arc` 的等价写法，画布的 y 轴向下，所以抬高要减去一段距离。

   ```swift
   let t = smooth(progress)
   let x = from.x + (to.x - from.x) * t
   let y = from.y + (to.y - from.y) * t - 4 * t * (1 - t) * lift
   ```

   起点和终点的额外抬升都是零，中点恰好抬高 `lift`。这让爪子能越过键帽，再落到目标上。

2. **压键与收爪**。`pressure` 同时控制爪尖下沉和键帽按下的深度。若没有新按键打断，爪子从按下后第 250 毫秒开始回程，用 180 毫秒回到静止位置。
3. **保持爪形**。`PawArtwork.extended(to:)` 只拉伸肩膀到手腕之间的像素，腕部以下的圆爪逐行原样复制。即使跨过半个键盘，爪尖也能保持原画的形状和笔触。
4. **带动身体**。`bodyMovement` 根据双爪位移计算侧倾和重心偏移。[EarMotion.swift](Sources/EarMotion.swift) 用弹簧模型驱动耳朵摆动和弯曲。[CheekHeat.swift](Sources/CheekHeat.swift) 根据近期敲击频率逐渐加深腮红，长按产生的自动重复不计入连击。

[PetView.render](Sources/PetView.swift) 先画音符和耳朵，再画身体、腮红与耳机，最后画键盘和双爪。两只爪子交叠时，最近敲击的那只在上面。动画计时器以每秒 60 次为目标刷新，所有动作结束后停止。

<a id="customize"></a>

## 换成自己的宠物

### 沿用 pupu 的姿势和轮廓

最省事的做法是把[原画](assets/小狗形象预览-扁平手绘-v2.png)放在绘图软件的底层，降低透明度，在上方描绘新形象。尽量对齐耳根、肩膀、手腕和爪尖。可以先改花纹、表情或衣服，保留棕色垂耳，最后隐藏参考层。

1. 导出 **1254 × 1254 像素**的透明 PNG，保留四周留白，关闭自动裁边。当前加载器会检查角色和耳机画布的尺寸。
2. 用新图替换 `assets/小狗形象预览-扁平手绘-v2.png`。如果想另存为 `assets/my-pet.png`，把 [build.sh](build.sh) 中的路径改为 `source_image="$assets/my-pet.png"`，并在 [.gitignore](.gitignore) 的素材白名单末尾加入 `!/assets/my-pet.png`。如果希望 README 也展示新形象，记得更新顶部图片路径。
3. 退出旧版，在仓库根目录执行 `bash build.sh && open "./pupu键盘侠.app"`。脚本会把新图打包为 `dog.png`，同时重新生成应用图标。建议先用「试敲按键…」验证，不用每调一次图就重新申请全局监听权限。

### 改了耳色、体型或姿势

当前程序按原画坐标和颜色拆层，无法自动识别任意动物的关节。下面的坐标以原图左上角为原点，向右为 x 正方向，向下为 y 正方向，单位是原图像素。

| 看到的现象 | 去哪里改 | 当前原画的标定值 |
| --- | --- | --- |
| 耳朵不动，或带走一块脸 | [EarArtwork.swift](Sources/EarArtwork.swift) 的 `leftBounds`、`rightBounds` 与 `separateEar` | 左框从 (72, 260) 开始，大小 182 × 382。右框从 (978, 260) 开始，大小 185 × 382。换成灰色或白色耳朵时，需改棕色筛选条件。同色耳脸可改用轮廓蒙版。 |
| 耳朵绕着错误的位置旋转 | [EarArtwork.swift](Sources/EarArtwork.swift) 的 `root` | 左耳根 (228, 272)，右耳根 (995, 272)。 |
| 抬爪时出现重影或缺口 | [PawArtwork.swift](Sources/PawArtwork.swift) 的 `leftBounds`、`outline` 和 `makeUndercoat` | 左爪框从 (164, 824) 开始，大小 270 × 250。右爪沿 x = 603 镜像。左右不对称时需分别描轮廓，并调整补底区域。 |
| 手臂接缝明显，爪尖拉长 | 同文件的 `shoulder`、`shoulderY`、`wristY` 和 `restingTip` | 肩线 y = 844，腕线 y = 942，静止爪尖为 (251, 1025) 和 (955, 1025)。 |
| 腮红或耳机错位 | [PetView.swift](Sources/PetView.swift) 的 `drawBlush` 和 `render` | 腮红中心为 (326, 712) 和 (890, 712)。耳机使用同尺寸的独立透明图，绘制时向下偏移 14 像素。 |

修改取样框时要让整个矩形留在画布内，耳朵和爪子的处理会直接读取像素。若新形象的前爪高度变化很大，还要对照 [PetKeyboard.swift](Sources/PetKeyboard.swift) 调整键位布局。

**换图后试一遍**。先静止观察肩膀接缝，再快速交替敲 A 和 G 检查同一只爪子的转向，接着交替敲 A 和 P 检查双爪补底，最后播放一段音频检查耳机位置。DDL 面板里的小狗头由 [DogCompletionButton.swift](Sources/DogCompletionButton.swift) 单独绘制，替换角色 PNG 不会改变这个按钮。

## 代码导览

| 想了解的部分 | 从这里开始 |
| --- | --- |
| 窗口、菜单栏与模块调度 | [App.swift](Sources/App.swift) |
| 从真实按键到虚拟键位 | [KeyboardMonitor.swift](Sources/KeyboardMonitor.swift)、[PetKeyboard.swift](Sources/PetKeyboard.swift) |
| 图层合成与动作 | [PetView.swift](Sources/PetView.swift)、[PawMotion.swift](Sources/PawMotion.swift)、[EarMotion.swift](Sources/EarMotion.swift) |
| 声音检测与音乐动画 | [SystemAudioPlaybackMonitor.swift](Sources/SystemAudioPlaybackMonitor.swift)、[MusicPlaybackMonitor.swift](Sources/MusicPlaybackMonitor.swift)、[MusicMotion.swift](Sources/MusicMotion.swift) |
| 日程读取、提醒面板与完成标记 | [CalendarReminders.swift](Sources/CalendarReminders.swift)、[PetCalendarBadge.swift](Sources/PetCalendarBadge.swift)、[DogCompletionButton.swift](Sources/DogCompletionButton.swift) |
| 素材处理、编译和本地签名 | [build.sh](build.sh)、[Info.plist](Info.plist) |
