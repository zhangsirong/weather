# 构建和配置

| 项目 | 来源和使用范围 | 维护方式 |
| --- | --- | --- |
| MARKETING_VERSION、CURRENT_PROJECT_VERSION | 工程配置写入 Info.plist | 归档前核对版本和构建序号，上传时不自动改号 |
| PRODUCT_BUNDLE_IDENTIFIER、APP_DISPLAY_NAME | Debug 使用独立沙盒，Release 使用原商店标识 | 真机安装前核对标识，避免替换原版。包名和显示名保持一致 |
| 天气服务与地区数据 | ZSRArea 和 ZSRAirQuality 组合公开预报与空气 URL，坐标打包在 Coordinates.json | 免费接口受非商业条款和限额约束，数据更新需验证旧 ID |
| 签名 | Xcode 开发者团队、证书、描述文件 | 证书按到期时间续签，凭据不提交到源码库 |
| WEATHER_GROUP | Debug 为 `group.com.zhang.myweather.Repair`，Release 为 `group.com.zhang.myweather` | 同一配置的主程序和 WeatherWidgets 在签名和 Info.plist 中使用同一组，扩展包名追加 `.widgets` |

客户端不含天气服务密钥或后台登录凭据。上传前检查包名、加密声明、最小系统、签名、符号 UUID、隐私清单和[回归范围](tests.md)。

主应用和扩展均使用 Version `1.4.0` 和 Build `1.4.0.01`。归档时分别检查生成的 Info.plist。上传时关闭自动管理构建号，上传后另行核对 TestFlight 显示的构建号和内测组状态。
