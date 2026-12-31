# 小猪天气的运行方式

Objective-C 和 UIKit 构建的 iPhone 应用，无登录、自建服务器或用户账户。启动时，场景代理创建主控制器。每个收藏对应一个天气页，读本地缓存，选中后按需请求和风天气。界面使用同一个城市对象处理搜索、收藏、定位推荐和天气查询。

- 地名取自包内地区表，地名相同的地区按编号区分。历史地名和代表点有覆盖范围限制，见 [数据来源](../README.md#来源与使用范围)。
- App 与组件各自通过 WeatherServiceVault 加载随构建生成的加密配置，ZSRQWeather 校验域名并构造请求。
- 查询用 HTTPS 对外发送所选城市的参考坐标，天气响应由 WeatherData 校验，空气响应由 ZSRAirQuality 单独校验，按城市隔离缓存。服务不可达、限频或缓存被系统清理时可能没有可用预报。
- 主应用只在前台维护定时器。独立的 [WeatherWidgets](../weather/WeatherWidgets) 扩展用 SwiftUI 和 WidgetKit 显示天气，由系统调度时间线。主应用与扩展复用地区请求、天气解析、缓存校验和出行建议逻辑。

ZSRPageView 管理两条异步请求，ZSRForecastHeader 组合当前天气、ZSRLifeIndex 提供的出行建议、ZSRHourlyView 的逐时曲线、空气质量、日照和生活指数。竖屏时作为列表头，宽屏和半开时移入可独立滚动的区域。ZSRWeatherCell 用同一周的温度范围绘制每日区间。ZSRMainViewController 负责城市翻页、定时器与详情展示。

## 相关文档

[数据流程](flows.md) · [权限](permissions.md) · [配置](variables.md) · [验证范围](tests.md)
