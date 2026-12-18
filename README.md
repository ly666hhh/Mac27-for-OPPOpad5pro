# Mac27-for-OPPOpad5pro

OPPO Pad 5 Pro（`OPD2511` / `OP6546L1`，12 GB RAM + 256 GB UFS 4.1，Qualcomm **SM8850P / Snapdragon 8 Elite Gen 5**）移植 **macOS 27.3（`26C5035r`，`arm64e`）** 的 UniXNU 纯源码进度与文档存档。

> **严格零二进制规范**：本仓库仅保存纯文本进度文档、移植指导书、UEFI 源码补丁与构建脚本。任何闭源固件、原厂分区备份、IPSW/DMG 镜像或编译二进制均被 `.gitignore` 排除，绝不提交入库。

## 硬件基线（`OPD2511` 12+256）

与已跑通的 OnePlus Pad 3 Pro（`OPD2513` / [`UniXNU-iceland`](https://github.com/zhangxucheng018/UniXNU-iceland)）芯片与外设 100% 一致（SM8850P、3392×2400 `XN251_P_D_A0024_vid`、双 `KTZ8869`、`NT36536` 触控、Adreno 840、6× `TFA98xx`、`WCN7860`、`SC8547D`），仅 3 处配置差异：

1. **12 GB RAM**：高段干净内存止于 `0xAFFDBEFFF`（`dts/iceland.dts` 中 `memory@8c0000000` 长度调整为 `0x2_00000000`，8 GiB）。
2. **256 GB UFS 4.1**：`sda` 总计 `61,853,696` LBA（4096 B/扇区）；`sda11`（`rawdump`）与 `OPD2513` 完全一致（LBA `49,736..115,271`）。
3. **当前安卓活动槽位**：`_a`（`OPD2511_17.0.2.300(CN01)`，BL 已解锁，KernelSU LKM root），空闲槽为 `_b`。

## 当前进度

- [x] **真机硬件基线采集与比对**：确认芯片、21 个 `reserved-memory` 与外设同源。
- [x] **UEFI + `UniXNU 0.1.0` + `DarwinBoot` 真机跑通**：
  - 修复 `FrameBufferSerialPortLib.c` 全帧刷缓存导致 Gunyah WDT 超时（见 `uefi-patches/FrameBufferSerialPortLib-fast-flush.patch`）。
  - 切换纯开源 EDK2/Mu-Silicium DXE + `SimpleFbDxe`（3392×2400），解决高通闭源 `ClockDxe`/`PmicDxe` 白屏问题并接入 `UniXNUPkg` / `DarwinBootPkg`（见 `uefi-patches/uefi-iceland-opd2511.patch`）。
  - 真机稳定进入 `UniXNU 0.1.0` 图形引导菜单并通过 PSCI + `tries=1` 无损回安卓。
- [x] **Phase 1 本机固件提取与 `_a` 槽备份**：78 个本机固件与新 `_a` 槽只读备份已完成本地留存（SHA-256 清单见 `handoff/phase1_firmware_manifest.txt`）。
- [ ] **Phase 2–5（进行中，路线 B）**：基于本机实测设备树重建 `UniXNU-sm8850-common` 并完成 WSL2 下 `xnu-12377` `kernel.macho` 编译与审核（执行细则见 `docs/OPD2511_macOS_路线B_执行指导书.md`）。
- [ ] **最终双系统分区与 macOS 27.3 安装**：待 Stage-3 内核在空闲槽跑通后再划出 `sda16`（`unixnu`）。

## 目录结构

| 路径 | 说明 |
| --- | --- |
| `docs/OPD2511_UniXNU_UEFI_存档说明.md` | 当前环境状态、UEFI 成果、已踩坑与安全红线存档 |
| `docs/OPD2511_macOS_路线B_执行指导书.md` | 路线 B 离线重建 `UniXNU-sm8850-common` 与编译 `kernel.macho` 执行指导书 |
| `docs/UEFI移植报告.md` | Mu-Silicium UEFI 移植排错记录 |
| `docs/BINARIES来源取证报告.md` | UEFI 二进制来源核查记录 |
| `uefi-patches/` | 实机验证通过的纯源码 UEFI 补丁与上游基线 commit |
| `handoff/phase1_firmware_manifest.txt` | 本机 78 个固件与新 `_a` 槽备份的纯文本 SHA-256 清单 |
| `tools/flash_boot_a_tries1.ps1` | 旧 `_b` 活动槽布局下已验证的 `IBootControl` + `tries=1` 刷写脚本（归档参考，当前 `_a` 槽请勿直接运行） |

## 致谢与上游参考

- [UniXNU/UniXNU](https://github.com/UniXNU/UniXNU) & [UniXNU/DarwinBoot](https://github.com/UniXNU/DarwinBoot) & [UniXNU/NativeMetal](https://github.com/UniXNU/NativeMetal)
- [zhangxucheng018/UniXNU-iceland](https://github.com/zhangxucheng018/UniXNU-iceland)（OnePlus Pad 3 Pro / `OPD2513` 移植参考）
- [Project-Silicium/Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium)
