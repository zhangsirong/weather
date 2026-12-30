# 小猪天气

iPhone 天气应用，基于原 Objective-C / UIKit 工程维护。[商店记录](https://apps.apple.com/app/id1135329500)沿用原来的 Apple ID。首次启动可直接点城市，也可以输入中文、拼音搜索。下拉刷新当前城市，左右滑动切换，右下角管理城市。城市管理会标出天气对应的北京时间以及缓存状态。重名地区会在天气页附上省级地区名。

## 1.4.0 小组件

先打开小猪天气，选择一座城市。长按主屏幕空白处，添加小组件，搜索「小猪天气」。小号显示实况和今日温度范围，中号增加未来 6 个整点的天气，大号再增加出行建议和之后 4 天的预报。

在 iOS 16 及以上，长按锁屏，轻点「自定」进入锁屏编辑。在日期位置添加单行天气，或在时钟下方添加圆形或矩形天气。锁屏可能显示城市名。App 内可从「数据 · Open-Meteo」打开添加说明。

所有组件跟随 App 当前城市，轻点即可回到 App。时间按北京时间显示。组件使用公开城市参考坐标，不请求定位。刷新由 iOS 调度，联网失败时标记缓存。实况达到两小时或跨过北京时间零点后，组件时间线会改为更新提示。

## 天气页

- 「出行建议」结合实况与未来 3 小时预报，提示带伞、防风、添衣或防晒。点按可查看依据。所有时间均为北京时间。
- 横滑「24 小时预报」查看气温曲线，点按时段查看降水概率、降水量、紫外线、气温、体感和风速。缺少时段时折线断开。在城市名或预报条外横滑切换城市。
- 「空气质量」显示美标 AQI、等级、PM2.5 和数据时间，点按可看 PM10 和估算来源。接口失败可在卡片上单独重试。
- 「日出日落」显示今天的两个时刻和白昼时长。弧线表示白昼时间进度，太阳位置为示意。
- 点按「生活指数」内的穿衣、带伞、紫外线、晾晒可查看使用的气象数值和判断依据。按未来几小时的天气在本机估算，晾晒还会考虑日落时间。
- 七日预报用统一刻度的温度条对比每天的高低温。大屏或展开 Duo 时，一侧滚动查看实况与新内容，另一侧独立展示七日预报。

[运行与测试说明](documentation/architecture.md) · [回归用例](documentation/tests.md)

[技术支持](https://my.feishu.cn/docx/Idaud1wSEoZL0NxtrrtctUvunxd) · [隐私政策](https://my.feishu.cn/docx/FoeEdO2NvoF5KoxSI7scVzFDnZd)

## iPhone Duo 和横屏

天气页按可用尺寸切换布局。外屏竖持时上下滚动，宽屏将当前天气和七日预报并排显示。使用 iOS 27.1 或更高版本的 SDK 构建时，半开状态会按 UIKit 提供的分区避开折痕，转动后也能上下分栏。切换时复用同一页和请求。快速选城随可用宽度排成三、四或六列。

## 用 Xcode 运行

打开 [weather.xcodeproj](weather/weather.xcodeproj)，选择 `weather` scheme 和 iPhone 模拟器即可运行。最低 iOS 15，测试目标需要 iOS 17 或更高版本。不需要安装 CocoaPods、配置 API Key 或启动后端。

| 配置 | 应用标识 | 用途 |
| --- | --- | --- |
| Debug | `com.zhang.myweather.Repair` | 小猪天气·测试，独立安装 |
| Release | `com.zhang.myweather` | 小猪天气，与商店版共用安装位置 |

真机签名需要选择自己的开发团队及可用的 App ID 和 App Group。扩展标识为主应用标识追加 `.widgets`。主应用和扩展的 `WEATHER_GROUP` 必须一致，详见[配置](documentation/variables.md)。保留旧版时请勿在手机上运行默认 Release 配置。不要用全局命令行参数把两个目标覆盖成同一包名。签名、描述文件和设备标识不应提交到仓库。

## 数据与网络

- [ZSRHttpTool](weather/weather/Tool/ZSRHttpTool.m) 使用系统 URLSession 走 HTTPS。首次联网时等待系统授权，单次请求的资源超时为 20 秒。失败后可以点按重试，刷新失败会保留上次成功的数据并标明缓存。天气与空气可各自展示，即使首次天气获取失败也能查看已成功获取的空气质量。
- [WeatherData](weather/weather/model/WeatherData.m) 分别解析当前天气和逐日预报，按北京时间显示。七日列表的降水百分比是当天最大降水概率，温度单位为摄氏度，逐日风速为当天最大值。缺失的降水概率不按 0% 显示。逐时预报从当前所在时段开始滚动展示 24 小时。按[接口定义](https://open-meteo.com/en/docs#hourly_parameter_definition)，13–14 时的降水概率取 14 时返回的值，气温对应 14 时。天气码和降水概率是独立字段，可能不同步。旧缓存缺少的字段会在下次联网成功后补齐。
- [ZSRArea](weather/weather/model/ZSRArea.m) 用地区编号区分同名城市。收藏与当前页保存在应用偏好中，天气缓存按编号分开。只有缺少新收藏记录且旧版仍有收藏时，才尝试从 `localDicts.plist` 按旧版地区表恢复名字唯一的城市，新增区县不参与旧名推断。若旧缓存已清理或地名有歧义，需要重新选择。旧缓存原文件不会被覆盖。
- 北京时间每到整点，前台会更新逐时窗口，跨日后会重算「今天」并刷新当前城市。离线时保留日期，标注「缓存已过期」。前台自动刷新按当前城市两项请求各自的时间调度，通常间隔 10 分钟。空气质量在整点额外检查。日照进度每分钟本地重绘。下拉刷新两项，点按错误提示只重试对应服务。
- 点按定位后，应用在本机根据大致位置推荐附近城市，需要用户确认。只向天气服务发送所选城市的参考坐标。服务方可收到 IP 和含城市参考坐标的请求网址，服务器日志可能保留 90 天，详见[服务条款与隐私说明](https://open-meteo.com/en/terms)。

## 测试

在仓库根目录执行。先用 `xcrun simctl list devices available` 选择专用模拟器，再将其 UDID 赋给环境变量 `SIM_ID`。

```sh
python3 Tools/check-areas.py
xcodebuild -project weather/weather.xcodeproj -scheme weather \
  -destination "platform=iOS Simulator,id=$SIM_ID" -parallel-testing-enabled NO test
```

单元测试覆盖重名地区、搜索、旧收藏迁移、异常响应、断网重试、缓存保护和联网等待。UI 测试使用独立测试包和真实天气接口，会改动该测试包的收藏。定位测试仅在专用模拟器执行，它会模拟深圳坐标、分别拒绝和允许定位，结束时重置测试包的定位权限。需要联网，若系统提示请先选择允许的网络范围。使用支持 iPhone Duo 的 Xcode 和模拟器时，另有 UI 测试会操作模拟铰链，验证折叠、展开、半开、旋转后所选城市和预报的相对位置。仅运行离线单测时在命令末尾追加 `-only-testing:weatherTests`。

## 来源与使用范围

空气质量来自 [Open-Meteo Air Quality API](https://open-meteo.com/en/docs/air-quality-api#citation) 与 Copernicus Atmosphere Monitoring Service（CAMS，含 CAMS ENSEMBLE 数据来源）。中国地区使用 CAMS 全球模型估算。直接展示服务返回的 [US AQI 分级](https://www.airnow.gov/aqi/aqi-basics/)，与国内站点发布的数值可能不同。紫外线分档参考 [UV Index Scale](https://www.epa.gov/sunsafety/uv-index-scale-0)，其他生活指数为应用自定义规则，详见[计算与降级逻辑](documentation/flows.md)。

天气数据来自 [Open-Meteo](https://open-meteo.com/) 的[预报接口](https://open-meteo.com/en/docs)，按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 标注来源，天气代码转成中文，数值取整。项目使用免费端点，限符合[非商业条件和调用限额](https://open-meteo.com/en/terms)的用途。引入收费、广告、订阅或规模化分发前须重新核对服务条件。

[地区坐标表](weather/weather/Coordinates.json)对应原版 [area.plist](weather/weather/area.plist) 内的 2,683 个编号，包含原版 2,565 个编号及 24 城新增的 118 个区级参考点。支持「南山区」「深圳市南山区」「shenzhen nanshan」等完整地域前缀，避免在地名拼接处错误匹配。主要依据 [GeoNames](https://www.geonames.org/export/) 地名数据（[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)）按省份和地名匹配、筛选和取整。部分旧站名另参考[中国气象数据网](https://image.data.cma.cn/static/doc/A/A.0012.0001/SURF_CHN_MUL_HOR_STATION.pdf)、[NOAA NCEI](https://www.ncei.noaa.gov/pub/data/noaa/isd-history.csv)、[莫索湾沙漠研究站](https://egi.cas.cn/ywgcz2020/mswsmyjz_164353/)、[Marine Regions](https://www.marineregions.org/gazetteer.php?id=5834&p=details) 等公开资料。历史站点、岛礁和行政区域使用代表位置或附近地理点，未逐站实测。原表不代表最新行政区划。天气属于数值预报，实际情况可能有差异。
