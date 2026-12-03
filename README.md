# 隙生 · 裂门之下

Windows x64 发布版只需双击 `build/releases/4.0.0/riftborn.exe`。可把这个文件单独复制到任意可访问的目录。程序启动时在系统临时目录展开 Flutter、Rust 和音画资源，正常退出时清理。游戏进度保存在 Windows 用户目录。

## 无尽下潜

- 从主菜单选择「无尽下潜」，带着牌组、遗物和折返模组连续穿过新的五层井区。路线、地形和敌阵由种子生成。每区的司闸掉落强化卡，并在进入下一井区时恢复 12 点生命。牌组达到 18 张后，奖励可替换已有牌。
- 熔脉对标记格上的敌人造成 4 点伤害，逆流把敌人向入口牵引 1 格，鸣晶清除护甲并造成 2 点伤害和破绽。地面标记在每轮开始时预告，都在敌方行动之后结算。
- 主动触发裂门两次可蓄满过载。按 `Q` 或点击「过载」预演，再确认引爆。两端及上下左右相邻格内的敌人各受 6 点伤害，随后拆除裂门。可以保留充能到下一回合。
- 模式有独立自动存档，可从标题画面继续。旧七层远征、每日轮值和战术演练也可从主菜单进入。

## 裂门远征

- 在三条战线上选两个空格刻门。敌人被推入、拉入或自行走进裂门时，会从另一端出现。出口被占据时，双方碰撞。每回合首次主动导流返还 1 能量。
- 主动送敌人穿门时，本回合第一名存活的穿门敌人会留下折返印记。花 1 能量可让它回到当时的入口，触发横波、碎甲或壁垒。落点有另一名敌人时双方各受 4 伤害。预演会显示落点、伤害，以及立即结束回合和先执行当前操作时各自预计损失的生命。
- 用「沉槌」把前排推到远处，让已宣告的攻击落空。也可以在敌人背后刻门，将它撞向另一条线。多余推力在撞壁或撞人时转为伤害。第四层用橙色格预告炉口，敌方行动后仍站在炉口上的敌人会受伤。
- 回合开始获得 3 能量并补到 5 张牌。结束回合时可留一张。鼠标悬停或触屏点选目标可查看出牌轨迹与结果。触屏预演后可点「打出」确认。点击「预演敌方」可查看敌人如何行动。键盘支持 `1`–`8` 选牌、左右方向键选目标、`E` 预演折返、`R` 保留、`Enter` 确认、`Space` 结束回合和 `Esc` 取消。
- 岗哨和警戒区给卡牌，封存库和警戒区给遗物。维修台每次可修理、强化一张牌或移除一张牌。路线、抽牌和奖励由种子决定，出牌和行程会自动存档。
- 「每日轮值」每天按 UTC 更新装备、模组和游戏种子，使用独立存档。当天可以继续进度或查看结算。
- 「战术演练」提供双门导流、横波双击、壁垒挡击和裂门对撞四个固定残局，可以立即重试，与远征和每日轮值的进度分开。

主菜单右上角可打开「显示与渲染」或切换声音。

3.2.1 的 Windows ZIP 和 Android 测试 APK 位于 `build/releases/3.2.1/`。Windows ZIP 解压后打开 `riftborn.exe`。Android 手机通常使用 ARM64 APK。

## 经典裂纹与联机

标题画面的「经典裂纹与联机」进入 2.2 版大厅，提供原单人远征、同屏对决和 RB4 局域网对局。裂门远征使用独立存档。

双方共用一条裂纹。让裂纹穿过回响、撞击折点或拍到墙上，用上一张牌留下的位置安排下一击。

你的回合抽 5 张牌，获得 3 点能量。点牌预览移动、碰撞、能量和生命变化，再点「打出」。手机上的出牌、设点和结束回合固定在底部。键盘可按 1–5 选牌，按回车确认。结束回合时弃掉剩余手牌。

花 1 点能量可在空刻度设置或移动金色折点。裂纹撞到它时打出 3 点伤害，剩余推力每格再加 1 点。撞击后，裂纹通常弹回出发格，折点在被撞的位置留下蓝色回响和焦痕。

双方都能引爆蓝色回响。推进经过它时打出 3 点伤害并继续前进，每回合最多回收 1 点能量。焦痕要等别处的折点被撞碎才开放。撞壁造成 2 点伤害，剩余推力最多再加 3 点，裂纹弹回中央附近。锚定先抵消推力，护盾再抵挡伤害，两者在持有者下次回合开始时清空。

远征首战用「断弦」打出 5 点，再用「分光」引爆回响打出 3 点、获得护盾并追回能量。有重牌时，也可以在回响背后放置新折点，从同一张牌打出两段伤害。反镜能向后推进，织机可追向折点或回响，浮砝能把裂纹直接移到折点旁边。

| 模式 | 内容 |
| --- | --- |
| 单人远征 | 连打四场。结束回合之前可以看见对手的第一步与整个反击回合会造成的生命损失。前三场胜利后，可换一张牌并回复 12 生命，或休整回复 24 生命。 |
| 同屏对决 | 共用一台设备，各自选牌组。交接时遮住手牌。 |
| 双机离线 | 两台设备连到同一 Wi-Fi 或热点。房主建房，对方在手机上扫码，或粘贴邀请码。对局只走 IPv4 局域网。 |

回声井每轮重新点亮上一处焦痕，震壁峡谷的撞壁伤害提高 2 点，无昼熔炉的回响提高到 5 点。破阵擅长轻推接重击，回镜可以向后抢回响，灯织能自己设点并沿任意方向追击。

大厅牌谱收录 18 张牌。每场最多 20 轮，双人按剩余生命判定胜负，单人远征判挑战失败。2.2 版使用新的自动存档，之前的对局记录保留在原键。双机需使用同一版，凭 `RB4-` 邀请建立 TLS 房间。断线时本局停止。

如果房主的设备显示多个 IPv4 地址，选两台设备共同所在的 Wi-Fi 或热点地址，再分享对应的邀请。

## 2.1.0 历史安装包

以下校验和对应 `build/releases/2.1.0/` 的历史安装包。Windows x64 解压后打开 `riftborn.exe`。Android 手机通常安装 ARM64 APK，x86_64 设备使用对应 APK。

| 文件 | SHA-256 |
| --- | --- |
| `riftborn-2.1.0-windows-x64.zip` | `8342c1f274b799c523efb34568b84b91a118cc82108cfe0691f4e26f03418cbd` |
| `riftborn-2.1.0-android-arm64-v8a.apk` | `01acc46e58f44dfa2f39836b9f52e3c459577584a93658cc579f0304307b655f` |
| `riftborn-2.1.0-android-x86_64.apk` | `54d25f6d1bc27b2091f9caf0dd26fd5ed1dcabb1880535df1329ae3ea8743a04` |

## 构建

项目使用 Flutter 3.47.9、Dart 3.13.7、Rust stable 和 Flutter Rust Bridge 2.11.1。构建 Windows 需要 Visual Studio 的 C++ 桌面开发工具，音频插件会通过 NuGet 获取 Windows Implementation Library。构建 Android 需要 Flutter SDK 指定的 Android SDK 和 NDK。

```sh
flutter pub get
python tool/build_portable.py
rustup target add aarch64-linux-android x86_64-linux-android
flutter build apk --release --target-platform android-arm64,android-x64 --split-per-abi
```

Windows 构建脚本将 Flutter 的发布产物和 Visual C++ 运行库打进 `build/releases/<版本>/riftborn.exe`。开发时可继续用 Flutter 自带的 Windows 运行和调试命令。Android APK 默认用本地调试证书签名，配置 `RIFTBORN_KEYSTORE`、`RIFTBORN_STORE_PASSWORD`、`RIFTBORN_KEY_ALIAS`、`RIFTBORN_KEY_PASSWORD` 可接入自己的发布证书。iOS 和 macOS 的原生构建需要 Xcode 与对应的 Apple SDK。

GitHub Actions 构建 Windows x64 单文件 EXE 和 Android ARM64／x86_64 通用 APK。在默认分支手动运行并勾选 `publish`，两项构建通过后会创建与 `pubspec.yaml` 版本匹配的 `v<版本>` 标签和 GitHub Release。推送匹配版本的标签也可触发发布。Android 正式发布使用仓库 Actions Secrets 中的 `RIFTBORN_KEYSTORE_BASE64`、`RIFTBORN_STORE_PASSWORD`、`RIFTBORN_KEY_ALIAS` 和 `RIFTBORN_KEY_PASSWORD`。

## 源码与验证

- `rust/src/api/descent.rs` 管理路线、卡牌结算、推拉与导流、环境伤害和预演。`lib/descent/` 用同一套规则驱动界面、移动轨迹和确定性存档。
- `tool/descent_art.py` 定义矿井、轨道、六种敌人和三张新牌面。用 `blender -b --python tool/descent_art.py -- render-output` 渲染，再运行 `python tool/export_descent_art.py render-output` 导出 WebP。`python tool/descent_lighting.py` 用 Pillow 和 NumPy 合成主菜单和四套战斗底图。`python tool/descent_audio.py` 生成 48 kHz、24 位立体声环境声与战斗音效。
- `rust/src/api/battle.rs` 管理裂纹、回合、牌效、预演和远征。`battle/catalog.rs` 定义卡表，`battle/ai.rs` 搜索敌方走法。Flutter 通过类型化桥接调用同一套规则。
- `lib/battle/match.dart` 处理本地对局和动作日志。`lan_match.dart` 与 `lan_wire.dart` 维护双机连接、合法性校验及状态同步。`table.dart` 与 `fracture_field.dart` 按 Rust 返回的触点驱动飞牌、轨迹、撞击、回弹与扣血。连发的双机动作按顺序播放，轨道底图独立缓存。
- `tool/expedition_art.py` 定义大厅、四处战场、18 张牌的模型与材质。用 `blender -b --python tool/expedition_art.py -- render-output` 渲染，再运行 `python tool/export_expedition_art.py render-output` 将图像导出到 `assets/expedition/`。工具需要 Blender 4.5 和 Pillow。`tool/print_art.py` 对应旧版线描与应用图标。

```sh
cargo test --manifest-path rust/Cargo.toml
cargo clippy --manifest-path rust/Cargo.toml --all-targets -- -D warnings
flutter analyze
flutter test integration_test/descent_test.dart -d windows
flutter test integration_test/fracture_test.dart -d windows
flutter test integration_test/fracture_test.dart -d <android-device>
flutter drive --profile -d windows --driver=test_driver/match_test.dart --target=integration_test/descent_performance_test.dart
```

Rust 接口变动后用 `flutter_rust_bridge_codegen generate --no-deps-check` 更新绑定。经典裂纹的着色器改动后用 `dart run tool/build_shaders.dart` 生成随应用打包的着色器包。

3.1.0 的 Rust 测试覆盖穿门、折返模组及对撞、射程与打断、炉口和远征分支。固定策略用两套装备搭配三种模组通关了 8 次种子战役。Windows 集成测试覆盖双门导流和折返、旧存档恢复、360 × 640 界面的触屏预演及每日轮值的独立存档。

3.2.0 通过 30 项 Rust 测试和 8 项 Windows 集成测试，覆盖演练成功、失败、重试和存档隔离。Windows ZIP 已独立解压启动。Android ARM64 APK 在真机上通过横波双击演练。两份 APK 均通过签名和 16 KiB ZIP、ELF 对齐检查。x86_64 APK 的运行仍待实测。

3.2.1 通过同样的 30 项 Rust 测试和 8 项 Windows 集成测试，新增裂门对撞、掉血对照及演练存档隔离的验证。解压后的 Windows ZIP 已在默认 Impeller 和 Skia 模式下启动。两份 Android APK 均通过调试签名、ABI 和 16 KiB ZIP、ELF 对齐检查。ARM64 APK 已在 PLK110 安装成功，锁屏中断了进战复测。x86_64 模拟器在无硬件加速的环境中未完成启动。

2.2.0 的 Windows 集成测试覆盖 360 × 640 界面、鼠标与键盘出牌、回响回能、自动存档、同屏交接及 RB4 局域网同步。20 项 Rust 测试通过。固定自动策略对每副起始牌组各跑八次，破阵、回镜、灯织分别通关 7、5、7 次。

## 渲染

对局使用 Flutter 2D。首次打开牌面详情时，支持 Flutter GPU 的设备会把饰纹烘焙成共享纹理。Android 使用 Flutter 的默认后端选择，支持 Impeller 的设备优先使用 Vulkan，可回退 OpenGLES，较老设备可走 Skia。Apple 平台采用 Metal，Windows 走 Flutter 的 ANGLE/Direct3D 图形路径。规则、战斗搜索和存档校验由 Rust 在 CPU 执行。

Windows 优先选用高性能显卡，Flutter 的垂直同步跟随桌面合成器。Android 会在当前分辨率下向系统请求高刷，由系统根据屏幕、电源和厂商设置选择。主菜单的「显示与渲染」可查看屏幕模式以及 Windows 合成器或 Android 分配给应用的刷新率。混合刷新率显示器上的 Windows 合成节奏由 Flutter 嵌入层和系统决定。

Windows 默认使用 Impeller。启动参数 `--renderer=skia` 可用于诊断显卡或驱动兼容性，经典模式仍使用预渲染的牌面插画。3.2.1 预加载战斗图片和音效文件，复用已加载的短音效，并精简进战转场和牌面绘制。

要复测 Windows 发布模式的帧时间，可用 `flutter build windows --release --target tool/release_combat_benchmark.dart` 构建基准程序，再从输出目录运行 `riftborn.exe --report=benchmark.json`。加 `--muted` 可测静音。基准从固定种子进入首场战斗，依次完成刻门、导流、折返和结束回合，并记录 Flutter 绘制各阶段的耗时。构建安装包时使用默认入口 `flutter build windows --release`。

Windows RTX A4000／60 Hz 的开声发布模式基准中，3.2.0 到 3.2.1 的首个敌方回合单帧耗时峰值从 35.8 ms 降到 28.0–29.7 ms。3.2.1 的战斗帧耗时 P95 为 12.9–15.6 ms，高于基线的 11.1 ms。首次进战仍有 39.4–47.7 ms 的慢帧。以上耗时从 Flutter 垂直同步开始计到光栅化结束，屏幕实际呈现时间需另行测量。

3.2.0 的冷、热战斗采样均使用同一套放门、穿门、折返和敌方行动。Windows RTX A4000 的 60 Hz 显示器上，穿门的帧间隔中位数为 16.67 ms。Android PLK110 真机在 120 Hz 下，穿门的帧间隔中位数为 8.30 ms。该手机支持 165 Hz，并在实测中把游戏保持在 120 Hz。当前 Windows 显示器的最高模式为 60 Hz。采样记录的是 Flutter 帧调度和绘制耗时，个别帧仍可能超过单帧预算。

## 2.1.0 历史发布包验证

16 项 Rust 测试通过，覆盖折点接触、焦痕、反向命中、出牌次序、锚定与护盾顺序、手牌隔离和确定性重放。固定自动策略对每副起始牌组各运行八次，破阵、回镜、灯织分别通关 3、5、8 次四战远征。样本用于检验可通关与重放，真人难度和平衡仍待实测。

Windows 通过四项集成测试，覆盖 18 张插画和 Logo 解码、360 × 640 窄屏直接查看预演和确认出牌与设点、撞击与存档恢复、同屏交接，以及 TLS 房间双方出牌与命中同步。另有一项独立测试验证了 18 个 Flutter GPU 饰纹均可显示。Windows ZIP 已解压启动，源码从独立目录也能构建并启动。两份 Android APK 通过签名和 16 KiB ZIP 对齐检查。

ARM64 发布包在 Android API 27 模拟器启动并通过首击检查。点「断弦」预览 5 点伤害，直接点击底部按钮出牌，敌方生命从 24 降至 19，折点留下焦痕，裂纹弹回中点。

x86_64 发布包已用默认的 Impeller OpenGLES 启动到大厅，并在以 Skia 启动的一轮测试中通过同样的首击检查。

Windows 与 Android x86_64 发布包经 ADB 转发建立 RB3/TLS 房间。双方各打出一次撞击，两端的生命值及回弹位置一致。Android 退出后，Windows 显示断线并停止对局。

物理热点、手机相机扫码入房、真机 Vulkan、帧率和内存仍待实测。iOS 与 macOS 安装包需在具备 Xcode 的环境中构建验证。

旧版五拍与围合原型保存在项目里，当前玩法使用独立存档键。
