# DUToffer

大连理工大学公开招聘活动日历的 HarmonyOS 原生客户端，使用 ArkTS、ArkUI 和 Stage 模型，目标 HarmonyOS API 24（6.1.1）。这是独立社区项目，不代表学校；活动以[学校就业网原文](https://job.dlut.edu.cn/)为准。

## 功能

- 宣讲会、组团招聘、双选会和空宣的日程与详情。
- 日期条、月历、关键词搜索及类型、校区、地点、学历、性质、城市筛选。
- 本地收藏、备注、收藏活动变化提醒。
- 系统日历写入、ICS 导出、分享、2×2 桌面卡片。
- 学校接口直连、有限并发、冷却提示、超时取消和缓存回退。
- 深浅主题与标签自动换行。

## 开发和测试

安装支持 API 24 的 DevEco Studio 与 HarmonyOS SDK，打开根目录，同步 OHPM 依赖并构建 entry。真机运行需使用自己的调试证书和绑定设备的 Profile。命令行步骤见[开发说明](docs/development.md)。

```sh
npm ci
npm test
python tools/check-contrast.py
```

测试转译实际数据层和 ViewModel，注入 Kit 替身与可控时钟；不能代替 ArkTS 编译、真机断网或应用市场检测。

## 数据和发行

应用在手机上直接请求学校接口，自动同步不依赖上游 GitHub Pages。仓库内置快照为空，联网后获取真实活动。源码许可不授予学校接口、商标和招聘内容的使用权，实际访问和发行条件需自行确认。

示例包名为 `com.example.dutoffer`，隐私政策 URL 默认留空。独立发行前配置自己的唯一包名、签名和 HTTPS 隐私政策，并按实际行为完成权限和备案等要求。仓库不含个人签名、密码、安装包或用户缓存。

## 资料

- [架构](docs/architecture.md)
- [数据接口](docs/data-api.md)
- [开发与验证](docs/development.md)
- [独立发行和隐私配置](docs/distribution.md)
- [刷新修复](docs/refresh-fixes.md)
- [公开范围与脱敏](docs/open-source-scope.md)

## 致谢与许可证

采集和标准化逻辑参考并移植自 [Dunn1127/dlut-career-calendar](https://github.com/Dunn1127/dlut-career-calendar)，参考版本 `70962f602425a1dc2c56210d28c253bc92c585dd`。新增代码采用 [MIT](LICENSE)，保留上游版权与 HarmonyOS 模板的 Apache-2.0 声明，见[第三方说明](THIRD_PARTY_NOTICES.md)。
