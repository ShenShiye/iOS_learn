# 箱包小账

用 Xcode 打开上一级目录的 `BagLedger.xcodeproj`，选择 BagLedger 和 iPhone 模拟器，按 ⌘R。支持 iOS 17 及以上，界面为简体中文，不需要第三方依赖。默认使用本机账本。首次打开点「进入演示账本」，或在「账本」顶部进入演示。演示中可在店铺右上角点「重新练习」，顶部点「退出演示」返回原账本。示例和练习数据仅存于内存。

## 通过微信邀请父母试用

1. 需要已加入 Apple Developer Program 的团队。在 App Store Connect 的「我的 App」创建对应 Bundle ID 的应用。只想练习可直接使用本机版。若需要共用真账，请先完成下方 iCloud 配置。
2. 选择 Xcode 的 BagLedger 和 Any iOS Device，点 Product → Archive，在 Organizer 选择 Distribute App → App Store Connect → Upload。选择支持外部测试的上传方式。当前版本为 1.0，构建号 2，再上传时递增 Build。
3. App Store Connect → App → TestFlight，先创建内部测试组，再建外部测试组「家人」。添加构建、填写测试说明和联系方式，按要求提交首次 Beta 审核。测试说明可写「无需注册。首次打开点进入演示账本，选择卖货、进货、退货或盘点。演示记录仅保存在内存中。」
4. 审核通过并可供测试后，在外部组的测试员页选择 Create Public Link，把 Tester Limit 设为 2。复制链接发到家庭微信群。链接可以转发，名额先到先得，父母都加入后可停用公开链接。每个构建从上传起最多可用 90 天。
5. 测试邀请和 iCloud 账本邀请分别操作。前者只安装应用，后者才会授予真实账本的访问权限。

**可以复制到微信**

> 爸妈，你们先在 App Store 装苹果的 TestFlight。点下面的链接，选「接受」再点「安装」。如果微信里打不开，就复制链接到 Safari 打开。找到金色箱子图标的「箱包小账」，点「进入演示账本」，先试试卖一件、退一件。上面有黄色的演示提示条时，随便练，不影响真账。先别录店里的真实库存。
> 【在这里粘贴 TestFlight 链接】

[苹果外部测试邀请指南](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/)

## 店里怎么用

1. 在「账本」填写经手人，两部手机分别填爸爸、妈妈。名字是操作标记，双方都有编辑权限。
2. 先用一部手机建商品。每个款号、颜色、尺寸组合只建一次。期初有货就填现有数量，系统会生成一笔期初进货。同批货不要再进一次。点商品详情可复制为另一个颜色或尺寸。
3. 卖货时搜款号，选对颜色和尺寸，输入数量和折后单价，核对金额及剩余库存。应用只记账，款项另行收付。
4. 退货从首页查原销售单，支持部分退货，按原价退款并恢复对应成本。换货分为先退后卖。进货填本批实际进价，盘点填数出来的总数和原因。录错可在流水里撤销该规格最后一笔有效记录。
5. 报表的净销售额扣除退货。销售毛利用移动加权平均成本计算，盘点盈亏、房租、人工和运费未计入毛利。按手机本地日期统计。金额以分保存，单价上限 999999.99 元，每个规格最多 99999 件。
6. 在「账本」导出后点分享，选「存储到文件」。CSV 供查阅，包含库存和流水，时间为 UTC，已撤销行仍保留。JSON 用于恢复，含商品缩略图。定期另存到安全位置。恢复会替换本机账本，先备份。云端和本机分开保存，无法自动合并。删除应用可能丢失本机数据。

## 两部手机共用库存

共享功能使用 CloudKit 和私密 CKShare 邀请。需要有 iCloud 权限的开发者团队、两台登录 iCloud 的 iPhone 和可用网络。默认的本机版不会自动同步。不要在两台手机分别建账再尝试合并。

1. 在 Xcode 的 Target → Signing & Capabilities 选择已加入 Apple Developer Program 的 Team。确认 Bundle Identifier 唯一，默认是 `com.shenshiye.BagLedger`。在开发者后台为这个 App ID 启用 iCloud 和 CloudKit，关联 `iCloud.com.shenshiye.BagLedger`。如果修改 Bundle ID，容器也要采用 `iCloud.` 加上新 Bundle ID。
2. 在 Target → Build Settings → All 搜索 `STORE_CLOUD`，把 Debug 和 Release 都改为 YES。此开关同时启用 Swift 编译条件及 `BagLedger/BagLedger.entitlements`。核对签名授权文件和 iCloud 容器，启用自动签名。仅使用免费个人团队时保留 NO。
3. 先在开发环境用样例实际建一份共享账本并保存一笔。CloudKit 自定义区为 `BagShop`，记录类型为 `BagBook`，字段为 `ledger`（Asset）及 `version`（String）。在 CloudKit Console 核对并将 schema 部署到 Production 后再发 TestFlight。开发数据不会随 schema 迁移。
4. 两部手机装同一环境的共享版，各自登录 iCloud。只在第一部手机点「账本 → 开启或找回 iCloud 账本」。首次会上传该手机的本机账本，已有云端账本就直接打开。选择仅邀请的人、可编辑，用系统分享面板把邀请发给另一人。接收方打开邀请并同意加入。以后通过「邀请家人或管理共享」管理权限。切回本机只切换当前设备，云端数据和原有授权保留。
5. 前台约每 20 秒检查更新，回到前台及下拉刷新也会读取。网络差时可能滞后。账本和缩略图按一个文件同步，每次写入按服务器版本核对，冲突会拒绝覆盖。提示未确认时请先联网刷新核对流水，避免重复录入。单账本上限 40 MB，适合小店试用，照片过多会影响速度。

## 安装与交付

- 本机试用可连接 iPhone，在 Xcode 选择自己的 Team 和设备运行，按提示启用开发者模式。免费个人团队的描述文件 7 天过期，需重新构建安装。更新前保留备份。
- 远程试用需要 Apple Developer Program。在 App Store Connect 建应用，Xcode 选择通用 iOS 设备，Product → Archive → Distribute App → App Store Connect，上传后在 TestFlight 添加外部测试组、提交所需审核并邀请父母。父母通过 TestFlight 接受邀请安装。每个构建最多 90 天，到期前上传新构建并更新。长期使用可考虑符合审核要求的 App Store 分发。
- 正式记账前，用临时商品在两部真机确认邀请、同步、同售最后一件、部分退货、断网重连、撤销和备份恢复。不要用真实流水做这一步。当前未验证两台真机共享或分发。

[个人团队限制](https://developer.apple.com/help/account/basics/about-your-developer-account) · [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) · [CloudKit 共享](https://developer.apple.com/documentation/cloudkit/shared-records)

## 图标设计记录

使用内置 imagegen 生成，已按 Xcode 要求输出无透明通道的 1024 × 1024 PNG，位于 [AppIcon.png](Assets.xcassets/AppIcon.appiconset/AppIcon.png)。

生成提示词

> Square 1024×1024 full-bleed iOS app icon artwork for an independent family luggage shop inventory ledger. Center one large, charming tactile minimalist 3D honey-gold leather travel case with a thick arched cream handle, two embossed leather straps and a contrasting ivory price tag hanging at the upper right with one thick dark teal checkmark. Straight-on view, very slight three-quarter turn for depth, friendly softly rounded corners on the case, polished gold highlights, soft ambient shadow. One bold recognizable silhouette at tiny size, occupying 74 percent of canvas width. Background is rich dark pine teal with subtle luminous gradient filling every pixel through all four square corners. Strong contrast. No text, no letters, no numbers, no outer frame, no rounded canvas mask, no white margins, no mockup.
