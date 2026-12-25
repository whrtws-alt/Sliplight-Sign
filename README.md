# Sliplight-Sign — 追光弯道 1.0.0 云端出未签名 IPA（给手机「全能签」签名用）

这个小仓库只干一件事：**用 GitHub 的 macOS 机器把已导出的 Xcode 工程编译成未签名 IPA**。
不需要 Apple 证书、不需要 Secret、不需要在仓库里放 Unity 工程。拿到 IPA 后传到 iPhone，用「全能签」选证书签名安装。

## 仓库里有什么

| 文件 | 作用 |
|---|---|
| `.github/workflows/build-ios-ipa.yml` | 云端流程：下载 Xcode 工程 zip → `xcodebuild` 编译（关闭签名）→ 打包 IPA → 上传 artifact |
| `tools/ios/build_ipa.sh` | 构建脚本（由 workflow 调用，一般不用动） |
| `README.md` | 本说明 |

## 要上传的 Xcode 工程 zip 在哪

在你电脑上：`Desktop/PPKDC/Sliplight.Unity/dist/Sliplight-1.0.0-xcode.zip`
- 大小 369,905,742 字节（约 352 MB），sha256 `8b88f2810657860aabb97b9a308cb6d0a043c79943a4aed068cf80c9d41fd967`
- 不要解压它，Release 附件直接传这个 zip。

---

## 操作步骤（全程在浏览器里，约 10 分钟 + 云端编译 10~25 分钟）

### 1. 新建 GitHub 仓库
GitHub 右上角 `+` → New repository → 名字如 `Sliplight-Sign` → 选 **Public**（公开仓库的 macOS Actions 分钟数免费；选 Private 也可以，但会消耗每月 2000 分钟里的 10 倍计费，首次编译约 150~250 分钟额度）。
不用勾选 README / .gitignore / license。

### 2. 把本文件夹里的两个目录传上去
打开新建好的仓库页面 → `Add file` → `Upload files` → 把本文件夹里的 **`.github`** 和 **`tools`** 两个目录一起拖进去（Windows 资源管理器里能看到 `.github` 文件夹；若被隐藏，在查看里勾选「隐藏的项目」）→ 下方 `Commit changes`。

> 如果拖拽后目录结构没保留（文件跑到根目录了）：改用 `Add file` → `Create new file`，文件名框里直接输入带斜杠的路径
> `.github/workflows/build-ios-ipa.yml`，把本文件夹同名文件的内容整段粘贴进去，Commit；再同样新建 `tools/ios/build_ipa.sh` 粘贴内容。
> （`build_ipa.sh` 是纯文本，用记事本打开复制即可。）

### 3. 把 Xcode 工程 zip 传成 Release 附件，拿到直链
仓库页面右侧 `Releases` → `Create a new release`：
- Tag：填 `v1.0.0-xcode`，点 `Create new tag`
- Title：随便写，如 `Xcode project 1.0.0`
- 把 `Sliplight-1.0.0-xcode.zip` 拖到附件区，等 352 MB 传完
- 点 `Publish release`

发布后附件链接就是：
```
https://github.com/<你的账号>/Sliplight-Sign/releases/download/v1.0.0-xcode/Sliplight-1.0.0-xcode.zip
```

### 4. 触发云端构建
仓库顶部 `Actions` → 左侧 `Build iOS IPA (unsigned)` → 右侧 `Run workflow`：
- 输入框 `Xcode 工程 zip 直链` 填上一步的链接
- 点绿色 `Run workflow`

等任务变绿（约 10~25 分钟，首次会下载解压 352 MB → 1.3 GB 工程再编译）。

### 5. 下载产物
点进这次运行 → 页面底部 `Artifacts` → 下载 `Sliplight-unsigned-ipa`（浏览器得到的是 zip）→ 解压得到：
```
Sliplight-1.0.0+1-unsigned.ipa
Sliplight-1.0.0+1-unsigned.ipa.sha256
```
（Artifacts 保留 14 天，过期就重新跑一次。）

### 6. 传到手机用全能签签名安装
把 `.ipa` 通过微信「文件传输助手」/ QQ / 数据线 / iCloud 传到 iPhone → 用「全能签」打开该 IPA → 选证书签名 → 安装（按全能签提示信任证书）。
这一步无需重新打包，IPA 本身已经包含 4 份随包许可文本（`Payload/Sliplight.app/Data/Raw/Licenses/`）。

---

## 常见问题

- **Actions 里找不到 Build iOS IPA (unsigned)**：确认 `.github/workflows/build-ios-ipa.yml` 路径没放错（必须在仓库根的 `.github/workflows/` 下）。
- **下载 zip 那步失败**：直链必须是「点开直接下载文件」的地址（`releases/download/...` 或 `releases/latest/download/...`），不要填预览页面地址；仓库是 Private 时需在 Settings → Secrets and variables → Actions 加 `XCODE_ZIP_TOKEN`。
- **编译失败（红色 ✗）**：点开失败步骤把红色报错那几十行复制回来，脚本/工程可按日志修（首次编译可能遇到 `SliplightHaptics.mm` 等报错，属预期，不要在上传材料里删东西）。
- **`runs-on: macos-15` 报镜像不可用**：编辑 workflow 把 `macos-15` 改成 `macos-14` 再跑。
- **产物文件名**：`Sliplight-1.0.0+1-unsigned.ipa`（1.0.0 = 版本，1 = build 号），是**未签名**包，直接装不了，必须经全能签签名。

## 版本信息（写死在导出工程里，无需改）
- 显示名：追光弯道　Bundle ID：`com.sliplight.racing`　版本：1.0.0 (1)
- 仅 iPhone、仅竖屏、iOS 16.0+、arm64 + Metal
- 120 / 180 / 1024 图标已随工程（`Images.xcassets/AppIcon.appiconset`）
