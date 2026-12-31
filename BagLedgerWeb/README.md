# 箱包小账网页版

单人本机 PWA，使用 HTML、CSS、JavaScript 和 IndexedDB，无运行时依赖。线上入口是 [箱包小账](https://shenshiye.github.io/iOS_learn/)。

在 VS Code 打开本文件夹，选择 Terminal → Run Task → 启动箱包小账。电脑浏览器打开 http://localhost:8080 。也可在终端运行 `python3 -m http.server 8080 --bind 127.0.0.1`。

在 iPhone 长期安装需要将本目录部署到 HTTPS 静态托管。用 Safari 打开最终地址，分享 → 添加到主屏幕。首次联网完成缓存后可离线使用。普通局域网 HTTP 地址无法启用 service worker 离线缓存。

商品支持拍照、相册、编辑、复制颜色和尺寸、停用与恢复。库存可按关键词和状态筛选。卖货、进货、部分退货、盘点和撤销都会保留流水，可按日期、业务类型或关键词查找。报表提供销售额、毛利趋势图和净销量排行。点柱子可查看当日金额。价格以分记账，库存成本按移动加权平均计算。演示数据在退出时清空。

「账本」页可分别导出库存、流水 CSV 和完整 JSON 备份。恢复支持现有网页备份以及原生箱包小账导出的 JSON 文件。导入会替换当前账本，先导出备份。

固定使用同一手机同一入口记账，每天导出备份并保存到文件或其他设备。清除浏览器数据、系统回收存储或换机可能丢失本机账本。不能承诺本地数据永久保留。两部手机没有同步，同一设备多窗口同时写入会拒绝旧版本覆盖，需刷新重试。

GitHub Actions 从 `master` 发布网页资源。更新静态文件时递增 `sw.js` 的缓存版本。iPhone 已添加到主屏幕时，联网退出并重新打开应用以启用新版。若仍显示旧界面，关闭 Safari 里打开的旧页面后再启动。保留网站数据，以便继续访问已有账本。

## 代码组织与格式

- `state.js` 包含当前账本状态与显示工具。
- `ledger.js` 包含库存、成本、退货、演示数据和备份校验。
- `storage.js` 负责 IndexedDB 写入和备份导入导出。
- `views.js` 负责页面与列表渲染。
- `reports.js` 负责时段统计、趋势图和销量排行。
- `forms.js` 负责商品和进销存表单。
- `app.js` 负责事件绑定与启动。
- `style.css`、`index.html` 和 `sw.js` 分别负责样式、入口和离线缓存。

这是无构建步骤的静态项目。各脚本通过 `defer` 按入口文件顺序加载，共享 `state.js` 的状态。调整文件名或顺序时，同时更新 `index.html` 和 `sw.js` 的缓存清单。

代码采用两空格缩进。VS Code 已配置保存时格式化，并推荐 Prettier 扩展。安装开发工具后可执行 `npm run format`。使用网页本身无需安装这些工具。

```sh
npm install
npm run format:check
npm run check
npm start
```

## 不买服务器怎么给家人使用

不需要购买或维护服务器。可以把这些静态文件放在免费托管服务上，使用其提供的 HTTPS 域名，再把链接发给家人。首次联网安装并完成缓存后，可以离线记账。免费服务可用性和政策可能变化，正式使用前应在父母所在网络确认能稳定打开。

直接发送 HTML 或 ZIP 到 iPhone 无法完成当前 PWA 的标准安装。Service Worker 不能注册在 `file:` 地址下，普通远程 HTTP 也不满足安全环境要求。Mac 的 `localhost` 是开发例外，父母手机上的 `localhost` 指向手机自身。

这版账本只保存在设备中，静态托管不等于上传账本或启用同步。网站资源的缓存和本机账本都需要维护，定期导出备份。若坚持完全不托管、从不联网安装，本项目当前不能提供可靠的 iPhone 安装包方案。

参考 [Service Worker 注册要求](https://developer.mozilla.org/en-US/docs/Web/API/ServiceWorkerContainer/register) 与 [GitHub Pages 静态托管](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages)。
