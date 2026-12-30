# 构建和配置

| 项目 | 来源和使用范围 | 维护方式 |
| --- | --- | --- |
| MARKETING_VERSION、CURRENT_PROJECT_VERSION | 工程配置写入 Info.plist | 归档前核对版本和构建序号，上传时不自动改号 |
| PRODUCT_BUNDLE_IDENTIFIER、APP_DISPLAY_NAME | Debug 使用独立沙盒，Release 使用原商店标识 | 真机安装前核对标识，避免替换原版。包名和显示名保持一致 |
| 天气服务与地区数据 | ZSRArea 和 ZSRAirQuality 组合公开预报与空气 URL，坐标打包在 Coordinates.json | 免费接口受非商业条款和限额约束，数据更新需验证旧 ID |
| 签名 | Xcode 开发者团队、证书、描述文件 | 证书按到期时间续签，凭据不提交到源码库 |

客户端不含天气服务密钥或后台登录凭据。上传前检查包名、加密声明、最小系统、签名、符号 UUID、隐私清单和[回归范围](tests.md)。

1.3.0 开发构建使用三段 Version `1.3.0` 和四段 Build `1.3.0.01`。归档时检查生成的 Info.plist。按 [Apple 说明](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleversion)，系统比较构建号时会忽略第四段。后续上传前须单独核实构建号能否区分，不能仅凭本地构建成功推断 TestFlight 会接受。
