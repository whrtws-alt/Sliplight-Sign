# Sliplight-Sign — 追光弯道 1.0.0 云端出未签名 IPA（给手机「全能签」签名用）

这个小仓库用于 **通过 GitHub 托管 macOS runner 将 Unity 导出的 Xcode 工程编译成未签名 IPA**，并自动将 `.ipa` 与 `.sha256` 附件回传至 GitHub Release 与 Actions Artifact，供 iPhone 使用「全能签」等自签工具选择证书签名安装。

## 最新版本：`1.0.0 (3)`（多车型 + 竖屏手感重构 + 修复陪跑转圈）

- **修复开局陪跑车辆转圈**：修正 `PlaceRival` 航向角弧度/角度单位混用导致的 57.3× 偏航放大，增加起步 1.6 s 直线过渡，AI 对手发车稳健笔直。
- **6 款独立车型建模**：告别统一车模，全新构建 6 类鲜明车型——`R8` 中置超跑、`SUV` 性能跨界 SUV、`SE` 家用三厢轿车、`GTI` 两厢小钢炮、`V8` 美式肌肉跑车、`HX` 赛道宽体超跑，车库展厅与赛道陪跑均混编上阵。
- **竖屏手游级触控重构**：单指模式升级为**浮动相对锚点滑动转向**（落指即居中不撞墙、超行程反打零死区）；新增底部可点按**「点按喷气」**按键并支持双指协同触发喷气；加入**入弯满舵自动辅助漂移**并柔和直道误触制动；经典双键热区同步放大。
- 包含此前全部 **P0 / P1 / P2** 优化（URP `WetRoad` 湿滑反光路面、四套主题合成器 BGM、隧道/冰洞混响、暗调摄影棚车库转台、GPU Instancing）。

### 直接下载未签名 IPA（`v1.0.0+3-xcode`）

- Release 页面：https://github.com/whrtws-alt/Sliplight-Sign/releases/tag/v1.0.0+3-xcode
- 未签名 IPA 直链：https://github.com/whrtws-alt/Sliplight-Sign/releases/download/v1.0.0+3-xcode/Sliplight-1.0.0+3-unsigned.ipa
- SHA-256 校验文件：https://github.com/whrtws-alt/Sliplight-Sign/releases/download/v1.0.0+3-xcode/Sliplight-1.0.0+3-unsigned.ipa.sha256

> 历史版本：`v1.0.0+2-xcode`（`1.0.0+2`）、`v1.0.0-xcode`（`1.0.0+1`）。

## 仓库结构

| 文件 | 作用 |
|---|---|
| `.github/workflows/build-ios-ipa.yml` | 云端流程：下载 Xcode 工程 zip（支持分卷清单校验）→ `xcodebuild` 编译（关闭签名）→ 打包 IPA → 自动附加至 Release 与 Artifact |
| `tools/ios/build_ipa.sh` | 构建脚本（内置 `normalize_plist` 自动清理 Windows 导出的 BOM/CRLF/`[]>` 并执行 `plutil -lint` 校验） |
| `README.md` | 使用与版本说明 |

## 手机安装步骤（全能签）

1. 在 iPhone Safari 打开上方未签名 IPA 直链（或将本地 `Sliplight-1.0.0+3-unsigned.ipa` 传至手机）。
2. 用「全能签」导入该 `.ipa` → 选择你的证书签名 → 安装并在系统设置中信任证书。

## 版本与包体信息

- 显示名：**追光弯道**　Bundle ID：`com.sliplight.racing`　版本：`1.0.0 (3)`
- 仅 iPhone、仅竖屏、iOS 16.0+、arm64 + Metal、随包 4 份开源许可文本（`Payload/Sliplight.app/Data/Raw/Licenses/`）
