# 权限与数据边界

没有远程用户角色或共享数据库。使用者在本机操作，iOS 隔离各安装标识的沙盒。

| 资源 | 操作与限制 | 执行位置 |
| --- | --- | --- |
| 大致位置 | 仅点按定位后请求使用期间授权。拒绝或超出范围可手选 | Info.plist、ZSRAddCityController |
| 网络 | 选城、刷新时向 Open-Meteo 查询天气及空气质量，两者仅发送城市参考坐标。拒绝联网时可查看仍存在的缓存 | ZSRHttpTool |
| 收藏和预报 | 偏好记录编号，Caches 分别保存单城天气与空气响应，其他安装标识不可读 | ZSRMainViewController、ZSRHttpTool |
| 小组件 | 主应用与对应扩展通过 App Group 共享当前城市编号、显示名、参考坐标及天气响应。文件不参与备份，首次解锁后可读。不共享用户定位、完整收藏或空气缓存 | WidgetStore、WidgetSync |
| 组件刷新 | iOS 调度时扩展可用城市参考坐标向 Open-Meteo 请求天气，服务可能收到 IP 和请求网址。无需定位权限。城市名标记为隐私敏感内容，锁屏是否隐藏取决于系统设置和组件样式 | WeatherProvider、WeatherFace |
| 外部链接 | 点按数据来源、政策或支持选项后交由系统打开 | ZSRMainViewController |
