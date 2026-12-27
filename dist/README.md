# 微信年鉴 · WeChat Wrapped

把你在 iOS 微信里一整年的聊天，做成一页可以翻阅、可以导出长图的年度报告。

同一份核心 `Wrapped.dylib`，同时支持 **TrollStore 巨魔注入、越狱 deb、自签重打包**。在微信内出现一个可拖动的「年报」悬浮球，点开即可生成报告。

## 功能

- 年度消息总量、发出 / 收到数量
- 活跃天数、最长连续活跃、最活跃的一天
- 每月消息量柱状图、24 小时消息分布
- 凌晨 0–5 点消息数量与占比
- 文字 / 图片 / 语音 / 视频 / 表情包 / 文件 / 红包转账 / 链接小程序的分类统计
- 文字总字数、平均每条字数、最长一条字数、最长语音
- 年度高频词（本机分词，前 15 万条文本消息抽样）
- 常用表情 Top 10、最常聊的人 Top 5、最热闹的群 Top 5
- 这一年的第一条与最后一条消息
- 年度人格标签（例如「深夜话痨」「表情包大户」「全勤选手」）
- 隐藏联系人和群名（匿名开关，导出长图时同样生效）
- 导出整份报告长图，交给系统分享面板
- 内置诊断页：数据库路径、是否加密、表结构、压缩字典状态等

## 下载包内容

```text
WeChatWrapped-1.0.0.zip
├─ core/
│  ├─ Wrapped.dylib                  通用核心（arm64 + arm64e，ad-hoc 签名）
│  └─ com.tencent.xin.wrapped.plist  越狱注入过滤配置
├─ jailbreak/
│  ├─ Wrapped_1.0.0_iphoneos-arm64.deb   rootless（Dopamine / palera1n rootless 等）
│  └─ Wrapped_1.0.0_iphoneos-arm.deb     rootful（传统越狱）
├─ selfsign/
│  └─ wrapped-patcher.py             把自己已解密的微信 IPA 注入成可签名包
├─ LICENSES/zstd-LICENSE.txt
├─ README.md
└─ INSTALL.md
```

## 三种安装方式（简版）

详细步骤见 [INSTALL.md](INSTALL.md)。

### 1. TrollStore / 巨魔（推荐）

1. 把 `core/Wrapped.dylib` 存到 iPhone 的「文件」。
2. 打开 **TrollFools**（需要已安装 TrollStore）→ 选择微信 → 导入 `Wrapped.dylib` → 注入。
3. 完全退出微信（上滑杀掉）再打开。
4. 进入任意页面，屏幕右侧出现墨绿色圆形「年报」悬浮球即成功。

也可以先跑 `selfsign/wrapped-patcher.py` 生成注入好的 IPA，再用 TrollStore 安装。

### 2. 越狱

- rootless（Dopamine、palera1n rootless 等）：安装 `jailbreak/Wrapped_1.0.0_iphoneos-arm64.deb`。
- rootful（传统越狱）：安装 `jailbreak/Wrapped_1.0.0_iphoneos-arm.deb`。

用 Filza 或 Sileo / Zebra 安装后注销，重新打开微信。文件会安装到：

- rootless：`/var/jb/Library/MobileSubstrate/DynamicLibraries/`
- rootful：`/Library/MobileSubstrate/DynamicLibraries/`

### 3. 自签

1. 准备 **你自己设备导出的已解密微信 IPA**（App Store 加密包注入后启动会失败）。
2. 电脑上安装 Python 和 LIEF：

   ```bash
   python3 -m pip install lief
   ```

3. 注入：

   ```bash
   python3 selfsign/wrapped-patcher.py WeChat_decrypted.ipa Wrapped.dylib WeChat-Wrapped.ipa
   ```

4. 用 Feather / ESign / 轻松签 / Sideloadly / SideStore 使用你自己的证书重签并安装。
5. 免费证书一般 7 天有效，可用 SideStore / AltStore 配自动续签；付费开发者证书按证书有效期。

> 自签会更换微信的签名与部分权限，登录、推送、钥匙串的表现取决于签名工具与证书；建议先用小号验证。

## 使用

1. 打开微信，点右侧的「年报」悬浮球。
2. 默认显示当前年份；用顶部的 `‹ 2026 ›` 切换年份。
3. 首次打开会扫描本机数据库并显示进度；之后读取本地缓存。
4. 右上角 **导出长图** 生成图片并调起系统分享。
5. 报告底部可以：
   - 打开「隐藏联系人和群名」；
   - 点「重新统计」强制重新扫描；
   - 点「诊断信息」查看数据库与压缩字典状态。
6. 长按悬浮球可以：打开报告、诊断信息、重置悬浮球位置。

## 数据口径

- 全部在本机完成：只读微信沙盒内的聊天数据库，**不联网、不上传、不修改原始消息**。
- 年度范围按设备本地时区的 1 月 1 日 00:00 到次年 1 月 1 日 00:00。
- 系统消息（Type 1000 / 10000 / 10002）不计入「消息」总数。
- 收发方向优先按 `Des = 0` 视为发出，并用 `Status = 2` 的样本做一次校正。
- 表情统计包含文本中的 `[微笑]` 这类方括号表情，以及常见 Unicode 表情。
- 高频词使用系统 `CFStringTokenizer` 中文分词；设置停用词；最多抽样前 15 万条文本消息。
- 自定义表情（Type 47）单独计入「表情包」，不进入「常用表情」榜单。
- 单聊 / 群聊榜单按本年度消息条数排序，公众号等 `gh_` 会话不进入榜单。
- 联系人名称取 `WCDB_Contact.sqlite` → `Friend.dbContactRemark` 的 protobuf 字段：备注（3）> 昵称（1）> 微信号（2）> wxid。
- 新版本消息被 WCDB 压缩时，会解密微信内置的 `MsgDict.zstd` 并用 zstd 字典还原文本。
- 数据缓存位于微信沙盒 `Library/Caches/Wrapped/`，可被系统清理；重新打开后按需重扫。

## 兼容性

- 运行环境：iOS 13.0 及以上；dylib 包含 arm64 与 arm64e。
- 目标 App：`com.tencent.xin`（微信）以及 `com.tencent.xinWeChat`。
- 数据库布局按 2026 年底的 iOS 微信结构编写，并带运行时探测：
  - `Documents/<md5(账号)>/DB/MM.sqlite`
  - `Documents/<md5(账号)>/DB/message_*.sqlite`
  - `Documents/<md5(账号)>/DB/WCDB_Contact.sqlite`
  - `Documents/<md5(账号)>/session/session.db`
- 不使用硬编码的微信类名：入口是独立 `UIWindow` + 悬浮球；数据库扫描按 `sqlite_master` 自动探测表结构。
- 微信升级后若字段变化，优先打开「诊断信息」查看实际表结构，再更新适配。

## 当前边界

- 如果微信开启了「聊天记录加密」，磁盘上的数据库会变成非 SQLite 明文。当前版本会跳过该库，并在报告中给出提示；先在微信设置中关闭聊天记录加密，再点「重新统计」。诊断页里的 `kind=encrypted/non-sqlite` 就是这一状态。
- 自签路线需要你自己已解密的微信 IPA 和自己的签名证书。
- 微信对注入环境可能有自己的检测策略；不同版本、不同环境（巨魔 / 越狱 / 自签）的表现需要分别验证。
- 词频为抽样统计；热词榜单不代表完整语义。
- 报告只做描述性统计（数量、时间、类型、词频），不做心理或关系判断。

## 从源码构建

需要 macOS、Xcode Command Line Tools（`xcrun`、`clang`、`lipo`、`codesign`）。

```bash
./build.sh
```

构建脚本会自动下载并生成 zstd 1.5.7 单文件解码器（`ThirdParty/zstddeclib.c`），然后产出：

- `dist/Wrapped.dylib`
- `dist/com.tencent.xin.wrapped.plist`
- `dist/Wrapped_1.0.0_iphoneos-arm64.deb`（rootless）
- `dist/Wrapped_1.0.0_iphoneos-arm.deb`（rootful）
- `dist/WeChatWrapped-1.0.0.zip`
- `dist/SHA256SUMS`
- `dist/build.log`

仓库内置 GitHub Actions 工作流（`.github/workflows/build.yml`），推送到 `main` 后会在 macOS runner 上构建并把产物推到 `artifacts` 分支。

## 诊断与反馈

长按「年报」悬浮球 → **诊断信息** → 右上角 **复制**。诊断文本包含：

- 微信 / iOS 版本与沙盒路径
- `MsgDict.zstd` 是否存在、能否解密
- 账号目录、数据库文件大小、文件头（判断是否明文 SQLite）
- `Chat_*` 表字段、样例行类型、`WCDB_CT_Message` 样本
- `WCDB_Contact.sqlite` 的表与字段
- 运行时捕获到的 WCDB 相关类名

分享诊断文本前请留意其中包含你的沙盒路径和部分数据库字段；不需要发给别人时只留在本机即可。

## 实现说明

- `Sources/WrappedStats.m`：数据库发现、联系人解析、消息扫描、聚合、探针。
- `Sources/WrappedZstd.c`：微信 `MsgDict.zstd` 解密 + zstd 字典解码封装。
- `Sources/WrappedUI.m` / `WrappedViews.m`：悬浮球、报告页、图表、长图导出、诊断页。
- `Sources/WrappedReport.m`：报告模型与缓存 JSON。
- `Sources/WrappedUtil.m`：MD5、protobuf 小解析器、格式化辅助。
- `Tools/wrapped-patcher.py`：基于 LIEF 的 IPA 注入脚本。
- `package.py`：deb 与发布 zip 打包。

## 参考与致谢

- 微信 iOS 数据库结构、联系人 protobuf 字段、`Chat_*` 方向与字段口径参考了公开项目 [chclt/oh-my-wechat](https://github.com/chclt/oh-my-wechat)（iOS backup adapter）。
- `MsgDict.zstd` 解密与 zstd 字典格式参考了 [BlueMatthew/WechatExporter issue #202](https://github.com/BlueMatthew/WechatExporter/issues/202) 中 yuzeguitarist 的公开说明。
- 旧版 iOS 微信 `Chat_` 表结构参考 [jiegec/wechat-dump](https://github.com/jiegec/wechat-dump)、[LovelyTeams/LovelyCarve-Plugins](https://github.com/LovelyTeams/LovelyCarve-Plugins) 等公开资料。
- zstd 解码器来自 [facebook/zstd](https://github.com/facebook/zstd) v1.5.7（BSD License，见 `LICENSES/zstd-LICENSE.txt`）。
- 注入与打包思路参考了 Theos / TrollFools / LIEF 的公开文档。

## 版本记录

- **1.0.0**：首个版本。悬浮球入口、三端通用 dylib、年度报告页面、长图导出、匿名开关、诊断页、zstd 压缩消息还原、rootless/rootful deb、LIEF 注入脚本。
