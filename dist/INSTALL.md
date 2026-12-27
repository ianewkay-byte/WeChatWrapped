# 安装说明

三种方式只用选一种。换方式前先卸掉旧的一份，再完全退出微信。

## 方式一：TrollStore / 巨魔

### 1A. TrollFools 直接注入（最省事）

1. 确认设备已安装 **TrollStore**，并且能在 TrollFools 里看到微信。
2. 把发布包里的 `core/Wrapped.dylib` 传到 iPhone（AirDrop / iCloud Drive / 文件 App 均可）。
3. 打开 **TrollFools** → 找到「微信」→ 点注入 → 选择 `Wrapped.dylib`。
4. 完全退出微信再重新打开。
5. 打开任意微信页面，右侧出现「年报」圆形悬浮球即成功。

说明：TrollFools 的入口名称在不同版本里可能叫「注入」「导入插件」，选择 dylib 的步骤一致。本插件不使用微信私有类名，注入后不需要额外开关。

### 1B. 先注入成 IPA，再让 TrollStore 安装

适合想把微信和插件一起重装的用户。

```bash
python3 -m pip install lief
python3 selfsign/wrapped-patcher.py 你自己解密的微信.ipa core/Wrapped.dylib WeChat-Wrapped.ipa
```

把 `WeChat-Wrapped.ipa` 发到 iPhone → 分享给 TrollStore → 安装。安装前先卸载原微信，聊天记录会跟随微信账号保留。

## 方式二：越狱

### rootless 越狱（Dopamine、palera1n rootless 等）

1. 用 Sileo / Zebra / Filza 安装 `jailbreak/Wrapped_1.0.0_iphoneos-arm64.deb`。
2. 注销（respring）后打开微信。
3. 如果没看到悬浮球：确认 `/var/jb/Library/MobileSubstrate/DynamicLibraries/Wrapped.dylib` 与 `com.tencent.xin.wrapped.plist` 都存在；在 Choicy / ElleKit 配置里确认微信允许加载插件。

### rootful 越狱（传统越狱）

1. 安装 `jailbreak/Wrapped_1.0.0_iphoneos-arm.deb`。
2. 文件位于 `/Library/MobileSubstrate/DynamicLibraries/`。
3. 注销后打开微信。

> 微信自身可能对越狱环境有限制；如果微信在越狱设备上主动限制功能，可用 Choicy 只对微信保留必要注入项，或改用 TrollStore 路线。

## 方式三：自签

适配工具：Feather、ESign、轻松签、Sideloadly、SideStore / AltStore。

### 准备

1. **已解密的微信 IPA**：从你自己的设备导出，确认 `Payload/WeChat.app/WeChat` 的 FairPlay 加密已去除（LIEF 显示 `encryption_info` 的 `crypt_id = 0` 或没有该段）。
2. **电脑**：Windows / macOS / Linux 均可，Python 3.9+。
3. **签名证书**：你自己的 Apple ID（免费 7 天）或付费开发者证书。

### 注入

```bash
python3 -m pip install lief
python3 selfsign/wrapped-patcher.py WeChat_decrypted.ipa core/Wrapped.dylib WeChat-Wrapped.ipa
```

脚本会：

- 找到 `Payload/WeChat.app/WeChat`；
- 为每个架构添加 `@executable_path/Frameworks/Wrapped.dylib` 加载命令；
- 移除原代码签名（由下一步的签名工具重新签名）；
- 把 `Wrapped.dylib` 放入 `Payload/WeChat.app/Frameworks/`；
- 生成新的 IPA，原 IPA 保持不动。

如果脚本提示 IPA 仍是加密包，说明拿到的还是 App Store 原包，换已解密 IPA 即可。

### 签名安装

1. 把 `WeChat-Wrapped.ipa` 导入 Feather / ESign / 轻松签 / Sideloadly。
2. 使用你自己的证书签名并安装。
3. 免费证书 7 天到期；可用 SideStore / AltStore 配合自动续签，或用付费证书。
4. 首次打开若出现「环境异常」或登录受限，先在设置里退出登录、重启微信再登录；仍异常时先用小号验证当前证书环境。

### 自签注意

- 自签会改变微信的签名身份，推送、钥匙串、部分系统权限可能和原版表现不同；这是重签名本身的特性。
- 签名工具若支持自定义 entitlements，可沿用原 App 的 entitlements；保存配置失败时，优先使用 SideStore / AltStore 的标准重签流程。

## 首次使用

1. 打开微信 → 点击右侧「年报」悬浮球。
2. 首次生成会扫描本机数据库，进度条会显示当前数据库 / 会话进度。
3. 完成后即可查看报告；右上角「导出长图」会生成分享图片。
4. 想更新当前年份数据：报告底部 →「重新统计」。
5. 想隐藏联系人 / 群名：报告底部打开「隐藏联系人和群名」。
6. 想排错：长按悬浮球 →「诊断信息」→ 右上角「复制」。

## 常见问题

### 看不到悬浮球

- 确认微信是 `com.tencent.xin`（或国际版 `com.tencent.xinWeChat`）。
- 确认完全退出微信后再打开，而不是切到后台。
- 越狱：确认 deb 安装到了正确前缀（rootless 的 `/var/jb`）；检查过滤器 plist。
- TrollFools：重新注入一次，并确认没有同时装入旧的 dylib。
- 自签：确认注入后的 IPA 是重新签名过的；未签名的 IPA 安装后启动即退出。

### 报告里没有消息 / 数据很少

1. 打开「诊断信息」，查看 `DB` 的 `kind` 字段：
   - `plain`：明文 SQLite，正常读取；
   - `encrypted/non-sqlite`：微信开启了「聊天记录加密」，先在微信设置里关闭该功能，再点「重新统计」；
   - `unreadable`：文件读不到，尝试在微信里多打开几个聊天让数据库刷新后再统计。
2. 检查 `Chat_*` 表是否存在、`tables` 数量是否大于 0。
3. 新账号或当年才开始使用，且所选年份没有记录时，空报告属于正常情况；用 `‹ ›` 切换上一年度。

### 高频词没有或者偏少

- 高频词只统计 Type 1 文本消息，且需要词语出现至少 2 次。
- 最多取样前 15 万条文本消息；数据量大时会在报告底部标注「抽样」。
- 全是图片 / 表情 / 语音的账号不会产生高频词。

### 表情榜只有方括号表情

- 微信表情大多以 `[微笑]`、`[捂脸]` 这种文本形式存储，插件会统计它们。
- 自定义表情包（Type 47）单独统计数量，不展开成具体图片名。
- 系统 Unicode 表情按组合字符统计，部分带变体选择符的表情可能拆成多个条目。

### 自签后微信通知不推送

重签会改变 App 的签名身份与部分系统授权，推送表现取决于签名工具与证书。可换 SideStore / AltStore 的标准重签流程，或改用巨魔 / 越狱路线。

### 微信升级后读不到新数据

先看「诊断信息」里的表结构与字段。新结构如果变化，保留诊断文本反馈；插件的数据层按 `sqlite_master` 自动探测列名，但微信改动较大时仍需要更新适配。

## 卸载

- 巨魔：TrollTools / TrollFools 移除注入项，或卸载重装微信。
- 越狱：卸载 `com.tencent.wrapped`。
- 自签：删除 App 后安装原版微信。

缓存文件位于微信沙盒 `Library/Caches/Wrapped/`，会随微信重装或清理缓存一起消失。
