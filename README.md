# Sliplight-Sign — 追光弯道 1.0.0 云端出未签名 IPA（给手机「全能签」签名用）

这个小仓库用于 **通过 GitHub 托管 macOS runner 将 Unity 导出的 Xcode 工程编译成未签名 IPA**，并自动将 `.ipa` 与 `.sha256` 附件回传至 GitHub Release 与 Actions Artifact，供 iPhone 使用「全能签」等自签工具选择证书签名安装。

## 最新版本：`1.0.0 (2)`（含 P0 + P1 + P2 全面优化）

- **P0 硬伤清零**：车身缩放与圆角偏航投影碰撞体对齐、6 条分叉口无缝路桥衔接、深色半透明熏黑车窗、高分辨率抗锯齿 HUD/圆弧与零重叠手势区。
- **P1 画面与手感拉升**：自研 URP `Sliplight/WetRoad` 湿滑反光路面（纵向霓虹倒影、落日高光、程序化水洼与雨滴波纹）、分赛道 `SplitToning` 电影调色与喷气色差、超跑巡航极速（260+ km/h）、完美起步 / 出弯小喷 / 尾流加速、漂移胎印、车底反光池与速度线。
- **P2 声景、车库与渲染合批**：车库与三条赛道主题合成器 BGM、隧道/冰洞动态混响、霓虹雨港雨声与尾流风噪、暗调三点布光摄影棚转台与拖拽赏车、集中式分片远距裁剪与全赛道不透明材质 GPU Instancing。

### 直接下载未签名 IPA（`v1.0.0+2-xcode`）

- Release 页面：https://github.com/whrtws-alt/Sliplight-Sign/releases/tag/v1.0.0+2-xcode
- 未签名 IPA 直链：https://github.com/whrtws-alt/Sliplight-Sign/releases/download/v1.0.0+2-xcode/Sliplight-1.0.0+2-unsigned.ipa
- SHA-256 校验文件：https://github.com/whrtws-alt/Sliplight-Sign/releases/download/v1.0.0+2-xcode/Sliplight-1.0.0+2-unsigned.ipa.sha256

> 历史首个跑通版本：`v1.0.0-xcode`（`1.0.0+1`，run `51712861306`，`macos-15-intel`）。

## 仓库结构

| 文件 | 作用 |
|---|---|
| `.github/workflows/build-ios-ipa.yml` | 云端流程：下载 Xcode 工程 zip → `xcodebuild` 编译（关闭签名）→ 打包 IPA → 自动附加至 Release 与 Artifact |
| `tools/ios/build_ipa.sh` | 构建脚本（内置 `normalize_plist` 自动清理 Windows 导出的 BOM/CRLF/`[]>` 并执行 `plutil -lint` 校验） |
| `README.md` | 使用与版本说明 |

## 手机安装步骤（全能签）

1. 在 iPhone Safari 打开上方未签名 IPA 直链（或将本地 `Sliplight-1.0.0+2-unsigned.ipa` 传至手机）。
2. 用「全能签」导入该 `.ipa` → 选择你的证书签名 → 安装并在系统设置中信任证书。

## 版本与包体信息

- 显示名：**追光弯道**　Bundle ID：`com.sliplight.racing`　版本：`1.0.0 (2)`
- 仅 iPhone、仅竖屏、iOS 16.0+、arm64 + Metal、随包 4 份开源许可文本（`Payload/Sliplight.app/Data/Raw/Licenses/`）
