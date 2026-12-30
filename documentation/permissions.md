# 权限与数据边界

没有远程用户角色或共享数据库。使用者在本机操作，iOS 隔离各安装标识的沙盒。

| 资源 | 操作与限制 | 执行位置 |
| --- | --- | --- |
| 大致位置 | 仅点按定位后请求使用期间授权。拒绝或超出范围可手选 | Info.plist、ZSRAddCityController |
| 网络 | 选城、刷新时向 Open-Meteo 查询天气及空气质量，两者仅发送城市参考坐标。拒绝联网时可查看仍存在的缓存 | ZSRHttpTool |
| 收藏和预报 | 偏好记录编号，Caches 分别保存单城天气与空气响应，其他安装标识不可读 | ZSRMainViewController、ZSRHttpTool |
| 外部链接 | 点按数据来源、政策或支持选项后交由系统打开 | ZSRMainViewController |
