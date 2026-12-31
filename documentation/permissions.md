# 权限与数据边界

没有远程用户角色或共享数据库。使用者在本机操作，iOS 隔离各安装标识的沙盒。

| 资源 | 操作与限制 | 执行位置 |
| --- | --- | --- |
| 大致位置 | 仅点按定位后请求使用期间授权。拒绝或超出范围可手选 | Info.plist、ZSRAddCityController |
| 联网 | 向和风发送城市参考坐标、API 请求头和应用标识，服务方可收到 IP。拒绝联网仍可查看已有缓存 | ZSRQWeather |
| 服务认证 | App 和组件读取各自的加密配置，仅向和风天气的 HTTPS 接口发送认证头，拒绝重定向。不读取旧内测包的手工输入，不往共享缓存写入认证头 | ZSRQWeather、WeatherServiceVault |
| 收藏和预报 | 偏好记录编号，Caches 分别保存单城天气与空气响应，其他安装标识不可读 | ZSRMainViewController、ZSRHttpTool |
| 小组件 | 主应用与对应扩展通过 App Group 共享当前城市编号、显示名、参考坐标及天气响应。文件不参与备份，首次解锁后可读。不共享用户定位、完整收藏或空气缓存 | WidgetStore、WidgetSync |
| 组件刷新 | iOS 调度时扩展使用同一凭据查询和风天气，无需定位权限。锁屏可能显示城市名 | WeatherProvider、WeatherFace |
| 外部链接 | 点按数据来源、政策或支持选项后交由系统打开 | ZSRMainViewController |
