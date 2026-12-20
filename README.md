# 灵爪收纳

从一张桌面照开始，核对圈里的物品，一次整理一件。中途可以暂停，下次接着做。整理完可以补一张完成照，左右拖动查看变化。

[下载 iOS 源码](https://github.com/Qszjlzz/LingZhuaShouNa/archive/refs/heads/main.zip) · [运行步骤](#用-xcode-运行)

![灵爪收纳的照片总览、单步指引、摆放示意和完成照对比](Documentation/Guide.png)

## 用 Xcode 运行

1. 在 Mac 上选择 **Code → Download ZIP** 并解压，或用 `git clone https://github.com/Qszjlzz/LingZhuaShouNa.git` 获取源码。项目使用 Xcode 27.2 验证，最低支持 iOS 18。
2. 打开本目录的 [SmartPawNest.xcodeproj](SmartPawNest.xcodeproj)。顶部选择 **SmartPawNest** 和一台 iPhone 模拟器，按 ⌘R。首次编译会将内附的 Core ML 模型转换为应用资源。
3. 从「拍照」切换到「整理空间」。模拟器可点「从文件选图」或「从相册选」。可先把 [演示桌面](UITests/SortingFixture.jpg) 和 [演示完成照](UITests/OrganizingShelfFixture.jpg) 拖进模拟器的照片 App，按顺序分别用作整理前和整理后的图片。两张均为同机位合成样例。
4. 若要先看空间布局，可改选 **SmartPawNest 空间预览**。该方案使用临时数据，正常使用请切回 **SmartPawNest**。

真机安装需要 Apple 开发团队、签名、可用的 Bundle ID 及主应用和扩展一致的 App Group 配置。

## 跟着照片整理

- **核对物品**　用标记和原图切换检查圈选。点圈可进入对应步骤，选错可以改名、移动、重画或移除。漏掉的物品可用照片旁的标记工具补圈。
- **照着图解做**　橙圈标出当前物品。能判断位置时，绿色箭头指向落点。看不清空位可以自己指定，也能保留原位。选择参考图是可选操作。
- **存入空间**　从总览进入「存入空间」，选择房间，移动、旋转或关联已有家具，确认后保存。整张桌子和单件物品分别记录。
- **暂停和复用**　暂停会保留进度。最后核对步骤时可以添加完成照，确认后保存。没有完成照时，示意只显示有位置依据的物品。结果页也可以添加或更换完成照，收藏摆法后可再次使用。

## 数据与验证

本机的拍照整理、识别、手动调整和前后对照无需服务器或 API 密钥。自动识别可能漏圈、认错或无法给出可靠落点。示意图是摆放建议，实际结果由用户自己拍摄。可选的在线服务需要另行配置，发送前请确认照片和可能的服务费用。账号与同步为本地演示。

在 Xcode 27.2 和 iOS 27.2 的 iPhone 17 模拟器上验证了本地流程。默认测试使用合成图片，外部相册、网络、实景测量及真机功能需各自的测试环境。可在仓库根目录运行以下单测，先将 `DEVICE_ID` 换成已启动模拟器的 UDID。

```sh
xcodebuild test -project SmartPawNest.xcodeproj -scheme SmartPawNest \
  -destination 'platform=iOS Simulator,id=DEVICE_ID' \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -only-testing:SmartPawNestTests
```

模型转换及许可见 [YOLOX 声明](Resources/YOLOX-NOTICE.txt)。离线房间样板保留了 [Three.js 许可](Resources/RoomPreview/atelier/THREE-LICENSE.txt)。演示和测试图片只供说明与测试，正式应用启动时不会预置成用户的物品或房间。
