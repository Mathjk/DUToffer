# 开发与验证

环境：支持 API 24 / 6.1.1 的 DevEco Studio、HarmonyOS SDK 和 OHPM；主机测试需 Node.js 18 或更新版本；配色检查需 Python 3，无第三方 Python 依赖。

```powershell
$env:DEVECO_STUDIO_HOME = '<DevEco Studio 安装目录>'
$env:DEVECO_SDK_HOME = '<HarmonyOS SDK 根目录>'
ohpm install
./tools/build.ps1 -Task assembleHap -BuildMode debug
```

发布构建可用 `-Task assembleApp -BuildMode release`。脚本只构建，签名由发行方在本地配置。未签名 HAP 不能作为通用真机安装包。

```sh
npm ci
npm test
python tools/check-contrast.py
```

tests/regression.cjs 转译实际非 UI 源码，使用 Kit 替身与可控时钟，包含十三组：并发合并、完成后冷却、失败重试、初始化竞争、过期窗口、部分失败数、原子缓存失败、超时迟到结果、HTTP 取消、限流、空宣接口和 ID、空宣采集、下架活动过滤。

测试不访问真实接口、不写日历、不用密钥。报告输出到忽略目录，不能代替系统编译、真机端到端或应用市场检测。

根目录 make-icon*.ps1 是图标及候选方案绘制源；make-shots.ps1 生成示意宣传图，依赖 Windows System.Drawing 和系统字体。示意图不能代替实际功能截图。

用自己的证书和设备 Profile 安装开发版，验证刷新、筛选、详情、收藏、权限、日历和卡片，并保留旧数据验证覆盖升级。
