# OPPO Pad 5 Pro (`OPD2511`) Stage-3 真机内核首启里程碑报告

- **日期**：2026-12-19
- **硬件**：OPPO Pad 5 Pro（`OPD2511` / `OP6546L1`，12 GB RAM + 256 GB UFS 4.1，Qualcomm SM8850P / Oryon V3 `MIDR=0x512f0021`）
- **目标系统**：macOS 27.3（`26C5035r`，`arm64e`，`Darwin Kernel Version 25.5.0` / XNU 12377）
- **结果**：**Stage-3 最小诊断内核（`opd2511_bringup_defconfig`）在真机上 100% 零 Panic 完整跑通至 BSD + APFS `Waiting on IOMedia`**（等待尚未划分的 `sda16` `unixnu` 根分区），`rawdump` (`sda11`) `OPD2513LOG01` 持久日志与 PSCI 自动回退安卓 `_b` 全闭环验证通过。

---

## 一、真机验证通过的关键里程碑

1. **双槽安全策略**：活动安卓运行在 `_b` 槽（ColorOS 17 `OPD2511_17.0.2.300`，KernelSU root 完整保留），仅刷写空闲槽 `boot_a` + `IBootControl::setActiveBootSlot(0)` + 独立校验 Primary/Backup GPT CRC32 设 `boot_a` `tries=1`。
2. **UEFI → DarwinBoot → XNU 12377 全链路跑通**：
   - `UniXNU 0.1.0` 加载 `Payload_RAM`（`0xAF0000000`）中的 200 MiB `UNXNFAT1` 压缩 FAT32 镜像。
   - `DarwinBoot` 完成 142 MB `MH_FILESET` 内核与 ADT 解析、窗口分配、`ExitBootServices` 交接并点亮右下角三色交接块（绿/青/紫）。
   - XNU 12377 真机日志确认：
     - `el1_pac_ok=1`、`current_el=1`、`midr=0x512f0021`、`key5_rw_mismatches=0`、`pacia_roundtrip_ok=1`
     - `pmap_startup() 2221642 page entries`、`vm_page_bootstrap: 2156102 free pages`（约 8.22 GiB）
     - `IONVRAM`、`AppleImage4 7.0.0`、`AMFI (Mac17,11)`、`Sandbox`、`Quarantine`、`EndpointSecurity`、`vnguard`、`AppleCredentialManager`、`CoreAnalyticsHub`、`mbinit`、`dlil_init`、`ifnet_attach (lo0)`、`com.apple.filesystems.apfs (v3200.60.7)`、`Apple System Policy (ASP)` 全部无报错启动。
     - 最终停在 `Waiting on <dict> IOProviderClass=IOMedia, UUID=B4BB1E99-650E-4957-AC53-2947E0878E44`（零 Panic）。

---

## 二、真机排错中定位并解决的 7 个根因

| # | 问题现象 | 根因 | 已验证修复（源码位置） |
| --- | --- | --- | --- |
| 1 | `boot_a` > 40.23 MiB 时 ABL 直接拒绝启动（无红屏） | `vbmeta_a` 将 `boot` 定义为 AVB `CHAIN` 分区；超长镜像覆写原厂 `AVB0` 导致 `ERROR_INVALID_METADATA`（即使解锁 BL 也致命） | 将原厂 2,368 B 签名 `AVB0` 重定位至 96 MiB `boot_a` 末尾 `0x5FFE000` 并更新 `AVBf` 的 `vbmeta_offset`（`tools/flash_boot_a_tries1.ps1` 自动写入，支持最大 95.9 MiB） |
| 2 | `UniXNU` 找不到任何 `SimpleFileSystem` | Android 16 + `init_boot` 架构下 ABL 忽略 `boot_a` 的 ramdisk 字段 | `BootShim_V5.S` 将嵌入内核流末尾的 `UNXNFAT1` 复制到 `0xAF0000000`（`Payload_RAM` 64 MiB `Reserv`），`UniXNURamDiskDxe` 直接挂载并缓存 Chunk 0/1（`uefi-patches/opd2511-stage3-uefi.patch`） |
| 3 | `DarwinBoot` 返回 `EFI_LOAD_ERROR` | 外层 `MH_FILESET` 与 79 个苹果 KEXT `cpusubtype=0xc0000002`，开源 LLVM 编出的 `com.apple.kernel` 为 `0x80000002`，`DarwinBoot.c:258` 做了全 32 位比对 | 改为与 `DarwinBoot.c:149` 一致的低 24 位掩码比对（`& 0x00ffffff`），并同步上游 `Entry.S` 绿块清缓存与 `MemoryWindow.h` |
| 4 | `source_corecrypto14_bootstrap` 调用苹果 `corecrypto` 时 `PAC Failure (IA)` | `UniXNU/scripts/unixnu/kernel.py` `linux_env()` 将 `DARWIN_TRIPLE` 写死为 `arm64` 且覆盖了 `CROSS_EXTRA_FLAGS`，丢失 `-fptrauth-function-pointer-type-discrimination`（苹果 `26C5035r` 要求 `div=0xe4fe`） | 在 `arch == 'arm64e'` 时启用 `arm64e-apple-ios{ver}` 与 `-fptrauth-function-pointer-type-discrimination`（`patches/unixnu-linux-arm64e/unixnu-linux-arm64e.patch`） |
| 5 | 256 GB 机型 `rawdump` 日志为空 | `iceland-board-ufs-pac.patch` 硬编码校验 `blocks <= OPD_UNIXNU_LAST_LBA`（512 GB 的 124M 扇区），256 GB 仅 61.85M 扇区被直接拦掉 | 改为 `blocks <= OPD_RAWDUMP_LAST_LBA`（`patches/iceland-xnu-12377/iceland-board-ufs-pac.patch`）；`OPD2513LOG01` 实机回采成功 |
| 6 | `PE_init_iokit` 内 `IODTGetICellCounts(NULL)` 空指针崩溃 | `UniXNU/scripts/unixnu/devicetree.py` 仅写出 Linux 的 `phandle`，未写出 XNU `FindPHandle` 查找的 `AAPL,phandle` | 在 `devicetree.py` 同步输出 `AAPL,phandle`（`patches/unixnu-linux-arm64e/unixnu-linux-arm64e.patch`） |
| 7 | `IOService::_Dispatch` 触发 `PAC Failure`（前两行 `0xa2a5` 签名、后两行 `0xbcad` 验签） | 开源 LLVM 无苹果 `__builtin_load_member_function_pointer`，`iig` 生成的 `SimpleMemberFunctionCast` 与 `OSMetaClass.h` 的 `_ptmf2ptf` 使用 `union` 类型双关未重签 PAC | 新增 `iig-pac-wrap.sh` 并在 `OSMetaClass.h` `_ptmf2ptf` 中用 `ptrauth_auth_and_resign` 按目标函数指针类型重签（`patches/unixnu-linux-arm64e/iig-pac-wrap.sh` + `patches/iceland-xnu-12377/iceland-arm64e-ptmf-workloop.patch`） |

此外，`unixnu.toml` 补齐了 `iceland` 完整启动参数（含 `use_contiguous_hint=0`、`interrupt-masked-debug-mode=0`、`sched_preemption_disable_debug_mode=0` 等），消除 4K 页 `arm_vm_init.c:1376` 的 `ARM_PTE_HINT` 断言。

---

## 三、下一阶段（Phase 6）

详见 [docs/OPD2511_macOS_Phase6_完整外设内核编译指导书.md](OPD2511_macOS_Phase6_完整外设内核编译指导书.md)：编译完整外设版 `iceland_macos_defconfig`（Adreno 840 GPU、LegacyDisplay、NT36536 触控、WCN7860 Wi-Fi/蓝牙、动态 256 GB `sda16` GPT 支持）。
