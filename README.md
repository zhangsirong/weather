# 小猪天气

iPhone 天气应用，基于原 Objective-C / UIKit 工程维护。[商店记录](https://apps.apple.com/app/id1135329500)沿用原来的 Apple ID。首次启动可直接点城市，也可以输入中文、拼音搜索。下拉刷新当前城市，左右滑动切换，右下角管理城市。城市管理会标出天气对应的北京时间以及缓存状态。重名地区会在天气页附上省级地区名。

## 1.4.1 和风天气内测

从 1.4.1.02 起，首次安装选城即可查询，升级继续使用已有收藏。App 和小组件自动连接和风天气，无需填写账号或密钥。点按「数据 · 和风天气」可查看数据来源和隐私说明。

签名 Mac 从登录钥匙串读取服务配置，为主应用和扩展分别生成加密资源。请勿提交凭据、生成的头文件、资源、归档或带请求头的日志。客户端可自行解密，存在凭据被提取的风险。公开发布前应评估服务端代发请求、额度保护、数据授权、备案和对外隐私政策。

## 小组件

先打开小猪天气，选择一座城市。长按主屏幕空白处，添加小组件，搜索「小猪天气」。小号显示实况和今日温度范围，中号增加未来 6 个整点的天气，大号再增加出行建议和之后 4 天的预报。

在 iOS 16 及以上，长按锁屏，轻点「自定」进入锁屏编辑。在日期位置添加单行天气，或在时钟下方添加圆形或矩形天气。锁屏可能显示城市名。在「数据 · 和风天气」中可查看添加说明。

所有组件跟随 App 当前城市，轻点即可回到 App。时间按北京时间显示。组件使用公开城市参考坐标，不请求定位。刷新由 iOS 调度，联网失败时标记缓存。实况达到两小时或跨过北京时间零点后，组件时间线会改为更新提示。

## 天气页

- 「出行建议」结合实况与未来 3 小时预报，提示带伞、防风、添衣或防晒。点按可查看依据。所有时间均为北京时间。
- 横滑「24 小时预报」查看气温曲线，点按时段查看降水概率、降水量、紫外线、气温、体感和风速。缺少时段时折线断开。在城市名或预报条外横滑切换城市。
- 「空气质量」优先显示国标 AQI、等级、PM2.5 和获取时间，点按可看 PM10 和来源。接口失败可在卡片上单独重试。
- 「日出日落」显示今天的两个时刻和白昼时长。弧线表示白昼时间进度，太阳位置为示意。
- 点按「生活指数」内的穿衣、带伞、紫外线、晾晒可查看使用的气象数值和判断依据。按未来几小时的天气在本机估算，晾晒还会考虑日落时间。
- 七日预报用统一刻度的温度条对比每天的高低温。大屏或展开 Duo 时，一侧滚动查看实况与新内容，另一侧独立展示七日预报。

[运行与测试说明](documentation/architecture.md) · [回归用例](documentation/tests.md)

[技术支持](https://my.feishu.cn/docx/Idaud1wSEoZL0NxtrrtctUvunxd) · [内测数据与权限](documentation/permissions.md) · [旧版隐私政策](https://my.feishu.cn/docx/FoeEdO2NvoF5KoxSI7scVzFDnZd)

## iPhone Duo 和横屏

天气页按可用尺寸切换布局。外屏竖持时上下滚动，宽屏将当前天气和七日预报并排显示。使用 iOS 27.1 或更高版本的 SDK 构建时，半开状态会按 UIKit 提供的分区避开折痕，转动后也能上下分栏。切换时复用同一页和请求。快速选城随可用宽度排成三、四或六列。

## 用 Xcode 运行

打开 [weather.xcodeproj](weather/weather.xcodeproj)，选择 weather scheme 和 iPhone 模拟器。最低 iOS 15，测试目标需要 iOS 17 或更高版本。项目无 CocoaPods 依赖。离线回归不需要个人凭据。联网调试和发布由开发者在[打包 Mac 上配置](documentation/variables.md)。

| 配置 | 应用标识 | 用途 |
| --- | --- | --- |
| Debug | `com.zhang.myweather.Repair` | 小猪天气·测试，独立安装 |
| Release | `com.zhang.myweather` | 小猪天气，与商店版共用安装位置 |

真机签名需要选择自己的开发团队及可用的 App ID 和 App Group。扩展标识为主应用标识追加 `.widgets`。主应用和扩展的 `WEATHER_GROUP` 必须一致，详见[配置](documentation/variables.md)。保留旧版时请勿在手机上运行默认 Release 配置。不要用全局命令行参数把两个目标覆盖成同一包名。签名、描述文件和设备标识不应提交到仓库。

## 数据与网络

- [ZSRHttpTool](weather/weather/Tool/ZSRHttpTool.m) 使用系统 URLSession 走 HTTPS。首次联网时等待系统授权，单次请求的资源超时为 20 秒。失败后可以点按重试，刷新失败会保留上次成功的数据并标明缓存。天气与空气可各自展示，即使首次天气获取失败也能查看已成功获取的空气质量。
- [ZSRForecastDecoder](weather/weather/model/ZSRForecastDecoder.m) 统一处理 UTC 与时区偏移、风速和概率。按北京时间显示，气温为摄氏度，逐日风速、降水概率分别取白天和夜晚两个值中较大者。未知概率保留空值。请求 48 个逐时点，界面滚动展示未来 24 个点。
- [ZSRArea](weather/weather/model/ZSRArea.m) 用地区编号区分同名城市。收藏与当前页保存在应用偏好中，天气缓存按编号分开。只有缺少新收藏记录且旧版仍有收藏时，才尝试从 `localDicts.plist` 按旧版地区表恢复名字唯一的城市，新增区县不参与旧名推断。若旧缓存已清理或地名有歧义，需要重新选择。旧缓存原文件不会被覆盖。
- 北京时间每到整点，前台会更新逐时窗口，跨日后会重算「今天」并刷新当前城市。离线时保留日期，标注「缓存已过期」。前台自动刷新按当前城市两项请求各自的时间调度，通常间隔 10 分钟。空气质量在整点额外检查。日照进度每分钟本地重绘。下拉刷新两项，点按错误提示只重试对应服务。
- 定位仅用于本机推荐，确认选城后使用城市参考坐标查询。和风天气可以收到参考坐标、IP、应用标识和认证请求头。详见[内测数据与权限](documentation/permissions.md)和[和风天气隐私政策](https://www.qweather.com/terms/privacy)。

## 测试

在仓库根目录执行。先用 `xcrun simctl list devices available` 选择专用模拟器，再将其 UDID 赋给环境变量 `SIM_ID`。

```sh
python3 Tools/check-areas.py
xcodebuild -project weather/weather.xcodeproj -scheme weather \
  -destination "platform=iOS Simulator,id=$SIM_ID" -parallel-testing-enabled NO test
```

单元测试覆盖重名地区、旧收藏、天气解析、断网重试、缓存保护和联网等待。UI 回归在专用模拟器上启用 Debug 测试响应，会改动独立测试包的收藏及定位授权。定位用例模拟深圳坐标、分别拒绝和允许定位并在结束后重置。iPhone Duo 另测折叠、展开、半开和旋转。真实请求与自动化回归分开验证。

## 来源与使用范围

天气与空气质量数据来自[和风天气](https://www.qweather.com/)，参见[来源声明](https://developer.qweather.com/attribution.html)、[天气预报](https://dev.qweather.com/docs/api/weather/)与[空气质量说明](https://dev.qweather.com/docs/api/air-quality/china-aqi/)。国标指数仅供参考。生活建议在设备上计算，详见[计算与降级逻辑](documentation/flows.md)。

当前版本在单台设备上按北京时间每月限制为 10,000 次请求，包括后台组件和失败尝试。不同设备、重装或同账号其他项目会影响实际总量，费用和余额以[和风控制台](https://console.qweather.com/)为准。

[地区坐标表](weather/weather/Coordinates.json)对应原版 [area.plist](weather/weather/area.plist) 内的 2,683 个编号，包含原版 2,565 个编号及 24 城新增的 118 个区级参考点。支持「南山区」「深圳市南山区」「shenzhen nanshan」等完整地域前缀，避免在地名拼接处错误匹配。主要依据 [GeoNames](https://www.geonames.org/export/) 地名数据（[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)）按省份和地名匹配、筛选和取整。部分旧站名另参考[中国气象数据网](https://image.data.cma.cn/static/doc/A/A.0012.0001/SURF_CHN_MUL_HOR_STATION.pdf)、[NOAA NCEI](https://www.ncei.noaa.gov/pub/data/noaa/isd-history.csv)、[莫索湾沙漠研究站](https://egi.cas.cn/ywgcz2020/mswsmyjz_164353/)、[Marine Regions](https://www.marineregions.org/gazetteer.php?id=5834&p=details) 等公开资料。历史站点、岛礁和行政区域使用代表位置或附近地理点，未逐站实测。原表不代表最新行政区划。天气属于数值预报，实际情况可能有差异。
