# Mac27-for-OPPOpad5pro

OPPO Pad 5 Pro（`OPD2511` / `OP6546L1`，12 GB RAM + 256 GB UFS 4.1，Qualcomm **SM8850P / Snapdragon 8 Elite Gen 5**）移植 **macOS 27.3（`26C5035r`，`arm64e`）** 的 UniXNU 纯源码进度与文档存档。

> **严格零二进制规范**：本仓库仅保存纯文本进度文档、移植指导书、UEFI 源码补丁与构建脚本。任何闭源固件、原厂分区备份、IPSW/DMG 镜像或编译二进制均被 `.gitignore` 排除，绝不提交入库。

## 硬件基线（`OPD2511` 12+256）

与已跑通的 OnePlus Pad 3 Pro（`OPD2513` / [`UniXNU-iceland`](https://github.com/zhangxucheng018/UniXNU-iceland)）芯片与外设 100% 一致（SM8850P、3392×2400 `XN251_P_D_A0024_vid`、双 `KTZ8869`、`NT36536` 触控、Adreno 840、6× `TFA98xx`、`WCN7860`、`SC8547D`），仅 3 处配置差异：

1. **12 GB RAM**：高段干净内存止于 `0xAFFDBEFFF`（`dts/iceland.dts` 中 `memory@8c0000000` 长度调整为 `0x2_00000000`，8 GiB）。
2. **256 GB UFS 4.1**：`sda` 总计 `61,853,696` LBA（4096 B/扇区）；`sda11`（`rawdump`）与 `OPD2513` 完全一致（LBA `49,736..115,271`）。
3. **当前安卓活动槽位**：`_b`（`OPD2511_17.0.2.300(CN01)`，BL 已解锁，KernelSU LKM root，双槽伴随分区均已通过完整 OTA 恢复），测试槽为空闲 `_a` 槽（`tries=1`）。

## 当前进度

- [x] **真机硬件基线采集与比对**：确认芯片、21 个 `reserved-memory` 与外设同源。
- [x] **UEFI + `UniXNU 0.1.0` + `DarwinBoot` 真机跑通**：
  - 修复 `FrameBufferSerialPortLib.c` 全帧刷缓存导致 Gunyah WDT 超时（见 `uefi-patches/FrameBufferSerialPortLib-fast-flush.patch`）。
  - 切换纯开源 EDK2/Mu-Silicium DXE + `SimpleFbDxe`（3392×2400），解决白屏问题；补齐 SEC `x0` FDT HOB、`High_RAM` 8.5 GiB + `Payload_RAM` 64 MiB、`BootShim_V5` 内核内嵌 `UNXNFAT1` 绕过 Android 16 `init_boot` ramdisk 限制、8 KiB 重定位 `AVB` 尾绕过 AVB `CHAIN` 分区 40.23 MiB 上限。
- [x] **Phase 1 本机固件提取与双槽安全备份**：78 个本机固件、实时 1.85 MB `/sys/firmware/fdt` 与 `_a` 槽只读备份已完成本地留存（SHA-256 清单见 `handoff/phase1_firmware_manifest.txt`）。
- [x] **Phase 2–5 离线构建 + Stage-3 真机首启零 Panic 跑通（V12 实机验证）**：
  - 修复 4 处 Linux `arm64e` XNU 交叉编译与 256 GB 适配根因（`-fptrauth-function-pointer-type-discrimination`、`iig`/`OSMetaClass.h` 成员函数指针 `ptrauth_auth_and_resign` 重签、`AAPL,phandle`、256 GB `OPD_RAWDUMP_LAST_LBA`）。
  - 真机验证 `Darwin Kernel Version 25.5.0`（macOS 27.3 `26C5035r`，`arm64e`）在 OPPO Pad 5 Pro 上 **零 Panic 完整跑通**至 `APFS v3200.60.7`、`ASP/AMFI/Sandbox` 与 `Waiting on IOMedia`（等待 `sda16` 根分区）；`rawdump` `OPD2513LOG01` 持久日志与 PSCI 自动回安卓 `_b` 全闭环验证通过。详见 `docs/STAGE3_BRINGUP_REPORT.md`。
- [x] **Phase 6 完整外设版 `iceland_macos_defconfig` 编译与真机首测零 Panic 通过（V2 实机验证）**：
  - 补齐 `IOGraphicsTypes.h` / `HIDDriverKit/IOHIDDevice.h`、交叉编译 128 个 `Ath12kWifi` 对象、接入本机 Adreno 840 固件校验、移除 `libBringupStubs.a`、实现 256 GB/512 GB 动态 `sda16` GPT 写保护、将 `UniXNURamDiskDxe` `PAYRAM` 窗口扩展至 64 MiB。
  - 真机验证 `OPD2511-Phase6-V2.img` 零 Panic 跑通 8 核 + `SoftwareAES` + `PSCI` + `SC8547D` 实时电池/快充遥测（`vbus=5051mV vbat=4423mV`）+ `APFS v3288.60.7` + `ASP`，平稳等待 `sda16` 根分区（详见 `docs/PHASE6_REPORT.md`）。
- [ ] **Phase 7 双系统分区与 macOS 27.3 安装**：通过 GitHub Actions macOS runner 生成 `Data` 种子与 `runtime`/`gpu-addon`，WSL2 组装 `userdata` 镜像，备份安卓 `/data` 后划出 `sda16`（`unixnu`，80–100 GiB）写入系统并进入 macOS 27.3 桌面。

## 目录结构

| 路径 | 说明 |
| --- | --- |
| `UniXNU-sm8850-common/` | 自建 SM8850P Format 2 SoC 源码仓库（`soc.toml`、`sm8850.config`、`sm8850.dtsi`、`patches/xnu-12377/`） |
| `patches/` | `OPD2511` 12+256 对 `UniXNU-iceland` 的适配 diff、Linux `arm64e` 构建兼容补丁与最小首启链接桩 |
| `docs/OPD2511_UniXNU_UEFI_存档说明.md` | 当前环境状态、UEFI 成果、已踩坑与安全红线存档 |
| `docs/OPD2511_macOS_路线B_执行指导书.md` | 路线 B 离线重建 `UniXNU-sm8850-common` 与编译 `kernel.macho` 执行指导书 |
| `docs/UEFI移植报告.md` | Mu-Silicium UEFI 移植排错记录 |
| `docs/BINARIES来源取证报告.md` | UEFI 二进制来源核查记录 |
| `uefi-patches/` | 实机验证通过的纯源码 UEFI 补丁与上游基线 commit |
| `handoff/` | 路线 B 审核报告、DTS 取证表、产物 SHA-256 清单与未执行的 `_b` 槽刷写草稿 |
| `tools/flash_boot_a_tries1.ps1` | `_b` 活动槽布局下已验证的 `IBootControl` + `tries=1` 刷写脚本 |

## 致谢与上游参考

- [UniXNU/UniXNU](https://github.com/UniXNU/UniXNU) & [UniXNU/DarwinBoot](https://github.com/UniXNU/DarwinBoot) & [UniXNU/NativeMetal](https://github.com/UniXNU/NativeMetal)
- [zhangxucheng018/UniXNU-iceland](https://github.com/zhangxucheng018/UniXNU-iceland)（OnePlus Pad 3 Pro / `OPD2513` 移植参考）
- [Project-Silicium/Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium)
