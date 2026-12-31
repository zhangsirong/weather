# 构建和配置

| 项目 | 来源和使用范围 | 维护方式 |
| --- | --- | --- |
| MARKETING_VERSION、CURRENT_PROJECT_VERSION | 工程配置写入 Info.plist | 归档前核对版本和构建序号，上传时不自动改号 |
| PRODUCT_BUNDLE_IDENTIFIER、APP_DISPLAY_NAME | Debug 使用独立沙盒，Release 使用原商店标识 | 真机安装前核对标识，避免替换原版。包名和显示名保持一致 |
| 和风天气 | Mac 登录钥匙串内的专用服务配置 | 在可信的打包机上运行 `Tools/install-weather-build.sh`，新机或轮换凭据时设置一次。无需在手机端设置 |
| 地区数据 | 地区编号和包内 Coordinates.json | 数据更新需验证旧 ID |
| 签名 | Xcode 开发者团队、证书、描述文件 | 证书按到期时间续签，凭据不提交到源码库 |
| WEATHER_GROUP | Debug 为 `group.com.zhang.myweather.Repair`，Release 为 `group.com.zhang.myweather` | 同一配置的主程序和 WeatherWidgets 在签名和 Info.plist 中使用同一组，扩展包名追加 `.widgets` |

## 天气服务打包

1. 在可信源码上运行安装脚本。工具只接受和风专属 API Host 和天气服务 API KEY，使用原生安全输入框。请勿把值放进环境变量、命令行、plist、工程文件或日志。
2. 后续 Archive 时，两个目标的 Prepare weather service 阶段分别调用本机工具。每次生成随机 AES-256-GCM 密钥，认证数据绑定包名、版本号和构建号。派生头文件仅用于本次编译，包内加密资源由对应的目标读取。TestFlight 与正式发布共用 Release 流程。
3. 缺少本机工具时，仅 Debug 模拟器支持离线回归。工具无法读到有效配置时构建会失败。不要在有发布凭据的账户下运行未审核的构建脚本。仅更换钥匙串中的值不会影响已发的包，轮换后需重打包并给旧版保留过渡期。
4. 归档时核对两套加密资源、包名、加密声明、签名、符号 UUID、隐私清单和[回归范围](tests.md)。本机工具的 `--verify` 可按文件路径检查域名、明文密钥及其 Base64 文本，不输出匹配值。对压缩包应先解压再检查。

客户端同时持有解密所需材料。加密可避免以明文随包分发，无法阻止持有安装包的人员提取服务凭据。严格保密需让受控服务端保管并使用密钥，还应设置服务方限额与监控。

主应用和扩展均使用 Version `1.4.1` 和 Build `1.4.1.02`。归档后核对 Info.plist，禁止上传自动改号。单独确认 TestFlight 内测组状态。
