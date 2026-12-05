# WyGram 1.1.13 原版身份定制版

已将 NextAlone/Nagram-iOS 从 `c896e0059ef6740349963534d7b2ea6688db22be` 至 `279f068a0c533057f0532bc0b3f7818576584304` 的 1463 个提交合入现有功能源码。显示版本为 1.1.13，构建号为 35。依用户本轮要求，应用标识使用原版的 `xyz.nextalone.nagram`，扩展、共享组及钥匙串组按原版身份派生。交付方式为 GitHub Release IPA，用户使用 LCSign 签名安装。

## 功能与数据

- 新实现集中在 `Nagram/WyGramCore`、`WyGramApp`、`WyGramChatList`、`WyGramSupport`、`WyGramUI` 以及三个更新模块。
- 迁移防撤回、防编辑、完整下载的阅后即焚照片保留和旧保留照片预览。
- 迁移四项独立幽灵模式、复读、转发到当前会话、文件导入、分享后备交接、共享账号启用和诊断。
- 迁移后台恢复、聊天加载反馈、键盘与长按菜单处理、设备型号识别、通知诊断及本机更新签名。
- 使用固定 WyGram 图标、顶部 Badge、圆角内部图标和启动 Logo。主设置分组仅提供 WyGram 和 WyGram 在线更新。
- 明确设置过的旧 WyGram 偏好首次映射到 Nagram 对应设置，已有 Nagram 设置优先。账号路径、消息记录和保留照片沿用原有标识。
- 普通消息菜单合并同功能复读项，提供单条复读与转发到当前会话。复读沿用 Nagram 的菜单排序与开关，双击复读保留原有行为。

API 从作者公开原始发行包核对，原版 API ID 为 37425841。构建选择被忽略且权限为 0600 的 `build-input/nagram-original-identity.json`，其中 API hash 与已核对原版一致。原版 `tg` scheme、App Store 应用编号和构建功能配置按 Nagram 发布流程设置。

## 本地后签名包

本机使用 Xcode 27.2、iOS 27.2 SDK 和 Bazel 9.2.0。`Make.py build --unsigned` 是本次 LCSign 交付新增的明确构建方式，保留主应用及六个扩展。普通签名构建继续使用上游签名检查。

`rules_apple` 对应补丁位于 `build-system/patches/rules-apple-unsigned.patch`，应用位置为 `build-system/bazel-rules/rules_apple`。本机依赖中已应用该补丁。

```sh
python3 -u build-system/Make/Make.py \
  --overrideXcodeVersion --bazelUserRoot=../nagram-bazel build \
  --configurationPath=build-input/nagram-original-identity.json \
  --xcodeManagedCodesigning --unsigned --buildNumber=35 \
  --configuration=release_arm64 --continueOnError
```

原始构建产物为 `bazel-bin/Telegram/Telegram.ipa`。本地交付包补充 ad-hoc 参考签名结构，文件名为 `WyGram 1.1.13.ipa`。个人签名由 LCSign 完成。应用与同签名的原版 Nagram 使用同一安装身份，覆盖安装需沿用现有 Nagram 的签名材料和实际授权。

## 验证范围

历次构建及组件检查记录见项目 outputs 和各版说明。本版的完整构建、保留功能回归及模拟器运行结果记录于 1.1.13 的构建报告。

LCSign 真机覆盖安装、原有真实账号升级、双方真实收发和完整 OTA 链路需安装后验证。用户已确认同证书下原版 Nagram 能收到远程通知。本版沿用该项目的应用 ID 和 API，实际后台及锁屏消息投递仍以手机收件结果确认。
