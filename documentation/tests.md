# 验证范围

[数据流程](flows.md)和[权限](permissions.md)对应以下用例。运行方式见 [README](../README.md#测试)。发布前先运行离线校验，再在专用模拟器跑 UI 测试。UI 测试在独立模拟器使用 Debug 专用和风格式数据，会改变测试包的收藏，定位用例会重置该包的模拟定位授权。仓库没有自动发布任务。

## 已有自动测试

| 场景 | 通过条件和失败分支 | 证据与类型 |
| --- | --- | --- |
| 免配置使用 | 首次查询、重启、数据来源页均无凭据入口。预报和空气数据可用 | testQWeatherWithoutSetupAfterLaunchAndRelaunch |
| 打包配置 | 两个目标各自携带加密资源，拒绝错误密钥、版本、包名、损坏和空数据。离线环境可用测试响应 | WidgetTests 中的 testWeatherConfiguration 系列 |
| 和风预报 | 三路响应合并、ISO 8601、单位、百分比、昼夜、来源声明、时段错位、拒绝异常主机、同城复用与换城隔离 | WeatherHourlyAndSunTests、ZSRFixtureProtocol |
| 城市索引 | 编号、坐标一一对应，新增区有父级城市，深圳和广州各区齐全 | Tools/check-areas.py，离线校验，可指定 GeoNames 原始压缩包复核 |
| 组件同步 | 无选城不请求、不展示示例，换城清除旧天气，拒绝同城与异城的延迟响应，坏文件可恢复 | WidgetTests，临时共享文件、固定时刻与请求桩 |
| 组件时间线 | 缓存复用、失败重试、联网恢复、整点滚动、两小时与跨日失效、旧版缓存和不完整响应 | WidgetTests |
| 组件界面 | 三种桌面、三种锁屏及长地名、负温、空白、过期等场景，断言图像尺寸并保留附件供目检。另测主应用内的添加说明 | testWidgetRendering、testWidgetHelp |
| 地名检索 | 南山、海珠命中正确区，不能误选山南、珠海。所有天气标题可区分，旧白云仍指贵阳 | ZSRArea、weatherTests 的搜索和迁移单测 |
| 首次联网与容错 | 等待授权有上限，断网和服务异常给出不同提示，坏响应不能覆盖成功缓存 | ZSRHttpTool、WeatherData、weatherTests 的请求桩集成测试 |
| 北京时间 | 跨年零点、13:55 刷新后 14:05 仍能到期、独立请求调度、过期标记与日照重绘 | WeatherData、WeatherRolloverTests，固定时刻单测 |
| 选城与重启 | 选深圳，重启保留，添加北京、左右切换和删除 | weatherUITests 的 testFirstCityAndRelaunch，联网端到端 |
| 区县和重名 | 拼音选南山，滑动切换两个朝阳，页面区分省份，管理列表有北京时间 | testDistrictAndDuplicateNames，联网端到端 |
| 可选定位 | 模拟器拒绝定位仍能手选，允许后先推荐，点按确认后有天气 | testOptionalLocationAllowsManualFallbackAndLocalSuggestion，联网端到端 |
| 双屏布局 | 展开、半开、旋转和合上时保持第二座城市及分栏位置 | testWeatherOnDuoKeepsSelectedCityAcrossDisplays，仅 Duo 模拟器 |
| 逐时与日照 | 整点窗口、午夜跨天、新旧缓存、可选字段异常、单位不符和零值。缺小时不挪用窗口之外的数据 | WeatherHourlyAndSunTests |
| 空气质量 | AQI 档位、PM 缺值、缓存时效、国标优先、同城删除、限频、离线和旧服务隔离 | AirQualityTests，含 URLProtocol 集成测试 |
| 独立降级 | 无天气时展示空气、空气失败保留天气、两项全失败独立恢复、下拉等待两项完成、首次授权恢复及取消后回调 | WeatherPanelTests、PartialServiceTests |
| 缓存保护 | 异常温度、单位、同城倒退、预报缩短、同时间修正和删除后延迟响应 | WeatherProtectionTests、AirQualityTests |
| 出行与生活指数 | 跨午夜与首尾时段，实况降水优先、体感下降、风速、紫外线、临近日落、缺失与过期 | LifeIndexTests |
| 趋势与大字号 | 负温、恒温、温度条复用、窄屏与大字号换行、旧缓存跨午夜点按逐时详情 | WeeklyRangeTests、WeatherPanelTests |
| 新版天气页 | 点按出行建议和逐时温度查看详情，核对逐时说明并横滑至第 24 时段，空气卡片、PM10、日出日落、生活指数说明，换城后回到首小时及滚动查看七日温度条 | testHourlyAirDaylightAndLife，真实接口端到端 |

## 后续测试

- 将独立包覆盖升级验证做成可重复的集成测试，检查旧缓存、已删除的收藏和新编号的优先级。
- 在真实网络受限环境观察首次授权、网络恢复和刷新失败后的重试。

## 未覆盖的环境

模拟坐标不能证明真实基站和 GPS 定位效果。日期单测不能证明系统在后台挂起时的实际唤醒时机。最低支持系统的运行表现和商店包的升级仍需相应设备验证。
