# 构建和配置

| 项目 | 来源和使用范围 | 维护方式 |
| --- | --- | --- |
| MARKETING_VERSION、CURRENT_PROJECT_VERSION | 工程配置写入 Info.plist | 归档前核对版本和构建序号，上传时不自动改号 |
| PRODUCT_BUNDLE_IDENTIFIER、APP_DISPLAY_NAME | Debug 使用独立沙盒，Release 使用原商店标识 | 真机安装前核对标识，避免替换原版。包名和显示名保持一致 |
| QWEATHER_HOST | 可选的构建参数，仅预填和风专属域名 | 不要把 API KEY 写入仓库、Info.plist、编译参数或安装包 |
| 地区数据 | 地区编号和包内 Coordinates.json | 数据更新需验证旧 ID |
| 签名 | Xcode 开发者团队、证书、描述文件 | 证书按到期时间续签，凭据不提交到源码库 |
| WEATHER_GROUP | Debug 为 `group.com.zhang.myweather.Repair`，Release 为 `group.com.zhang.myweather` | 同一配置的主程序和 WeatherWidgets 在签名和 Info.plist 中使用同一组，扩展包名追加 `.widgets` |

客户端不含天气服务密钥或后台登录凭据。上传前检查包名、加密声明、最小系统、签名、符号 UUID、隐私清单和[回归范围](tests.md)。

主应用和扩展均使用 Version `1.4.1` 和 Build `1.4.1.01`。归档后核对 Info.plist，禁止上传自动改号。单独确认 TestFlight 内测组状态。
