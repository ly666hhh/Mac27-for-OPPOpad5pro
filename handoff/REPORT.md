# OPD2511（OPPO Pad 5 Pro 12+256）macOS 27.3 路线 B — 执行报告（Phase 2–5，纯离线）

> 执行日期：2026-12-19（Asia/Shanghai）  
> 工作根目录：`E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\`  
> WSL 工作区：`/home/hh/opd2511/unixnu-ws/`（Ubuntu-24.04 ext4）  
> 终审结论入口：本文件 + `handoff/artifacts_sha256.txt` + `handoff/sm8850_dts_audit.md` + `handoff/logs/`

## 0. 红线自查与总状态

**红线执行声明**
- **全程未执行任何 `adb`、`fastboot`、`dd of=/dev/block/*`、`sgdisk`/`parted`/`wipefs`/`mkfs`、`service call`、设备重启/写分区命令。** 所有命令都只在 Windows 本机项目目录与 WSL2 `Ubuntu-24.04`（`~/opd2511/unixnu-ws/`）内操作本地文件/本地缓存。
- 未修改或执行 `tools/flash_boot_a_tries1.ps1`、`out/Mu-iceland-UNIXNU.img`、`OPD2511_UniXNU_UEFI_存档说明.md`；仅为写草稿**只读**参考了前两者及 GPT 证据。`out/Mu-iceland-UNIXNU.img` 复核 SHA-256 仍为 `7644a8ac...`（见 `artifacts_sha256.txt`）。
- 未运行 `./unixnu build userdata`；未分区、未生成 userdata 镜像。
- 所有固件/源码/编译产物只放在 `inputs/`、`out/`、`.cache/` 或 WSL 工作区；`handoff/OPD2511-Stage3-Candidate.img` 是指导书 Phase 5 明确指定的候选测试镜像例外；未 `git add`/提交任何固件或二进制到任何 Git 仓库。
- `tools/flash_boot_b_tries1.ps1.draft` 仅写文件并做 PowerShell AST 语法解析（未执行其中任何语句）。自动化执行日志在 `handoff/logs/`。

| 阶段 | 状态 | 结论 |
| --- | --- | --- |
| Phase 2 环境、源码、工具链 | **PASS** | WSL ext4 工作区部署完成；9 个外部固定源码缓存就位；官方 Linux 工具链构建成功（含 `__builtin_xnu_type_*` 的 clang 24.0.0git、ld64-956.6、migcom/iig/lzfse、dtc 1.7.0）。 |
| Phase 3 DTS / 审计 / sm8850-common | **PARTIAL（证据缺口）** | `dtc` 编译 **0 error**；`sm8850.dtsi` 与 `iceland.dts` 适配完成；但 `evidence/dtree.tar` 实际仅含 1 个符号链接（1536 B），不是完整 DT 归档，导致部分 `[X]` 值无法完成 OPD2511 本机证据闭环。详见第 3、7 节与 `sm8850_dts_audit.md`。**不能作为“全部条目已由 dtree.tar 核对”宣称通过。** |
| Phase 4 内核编译 | **PASS（最小 Stage-3）/ 完整 defconfig 未通过（外部 macOS SDK 头缺失）** | `opd2511_bringup_defconfig` 产出合法 arm64e `MH_FILESET` 内核 142,147,584 B，退出 0；完整 `iceland_macos_defconfig` 在 archive-11 因本机无 macOS SDK `IOKit/graphics/IOGraphicsTypes.h` 失败，已如实记录并按指导书降级，未改原 `iceland_macos_defconfig`。178 个补丁全部干净应用（0 reject）。 |
| Phase 5 离线 payload / 候选 boot.img / 草稿 | **PASS（最小诊断范围，缺项已标注）** | 官方 `payload.build()` 生成 200 MiB 最小诊断 payload；官方 `bootimg.build()` 以 `uefi-chunks` 压缩得到 41,566,208 B 候选镜像（fit 96 MiB `boot_b`），全家桶自校验通过；`boot.json` 写出；`.ps1.draft` 写好且未执行。缺 `trust_cache`/`data_ramdisk`/`gpu_addon`/完整 runtime，硬件未启动验证。 |

## 1. 仓库与工具链基线（可审计）

| 项目 | 固定版本/说明 |
| --- | --- |
| `UniXNU`（WSL 工作区） | **`5bb44887521c316c5a902a720c4595838be56db2`**（2026-12-18，最新 main；子模块 23 个全部初始化并本地化为 LF） |
| `UniXNU-iceland` | 基线 **`4600ec2a65bd16abdb7c97958afa62559ac1cc14`**；本地修改 8 个文件（见 `handoff/opd2511_iceland.patch`） |
| `UniXNU-sm8550-common`（参考） | `507be685956d29a7e0f256f44547b732618c5375`（仅参考结构/补丁；未搬入任何 SM8550 寄存器值或 kits） |
| `UniXNU-sheng` | `6631a6b9ad063570ea3c3b8713d7563d2e016755` + 8 个固定子模块（`Ath12kWifi b5c542ab`, `QcaBluetooth 745fa872`, `QcomDwc3 f5edd26d`, `QcomIris 99942ebc`, `ShengHidInput 07f2c525`, `ShengNovatekTouch a716c517`, `ShengPreflight 9cfc8d2c`, `ShengUfs 86a85bb8`） |
| `NativeMetal` | `91d38c1edbcd3bb5493a34fad80163f6ed2f1b9b` |
| `UniXNU-mondrian`（仅取工具链兼容补丁） | `dbef68d61974ff5e39310f653d148679b9d67fda`；取 `ptrauth-string-discriminator.patch` |
| `UniXNU-sm8850-common`（新建） | 7 个纯文本文件（见 `handoff/sm8850-common/`）；未创建 Git 仓库/未提交，按任务要求直接放 WSL 工作目录 |
| `uefi-iceland` | `c8ba92429f55b99803c5e444273dc6f251b9b465`（既有 Checkout；只读用于 UEFI FD/BootShim/FDT） |
| 外部固定源码缓存 | `xnu ac9718fb`, `libplatform b7ed7cf5`, `libdispatch 701f4d1a`, `AvailabilityVersions 149b1777`, `libpthread 1f4f5265`, `corecrypto-2023 11fba65b`, `IOStorageFamily 7edb88fb`, `IOHIDFamily e31e90a2`, `edk2/mu_basecore cfb93724`；WSL `UniXNU/out/feeds/<stem>-<sha1[:8]>`，均与 `unixnu.lock`/OS profile pin 一致（`fetch.log`、`status.json`） |
| 工具链 | 官方 `scripts/linux/setup-toolchain.py` 在 `/opt/unixnu-linux`：**clang 24.0.0git**（pinned LLVM `58c46bae21181fb4240cf964461bea738d96d50e` + `llvm-xnu-builtin-type.patch`），**ld64-956.6**，cctools-port/`migcom`/`iig`/`lzfse`/host shims，`dtc 1.7.0`，`cmake 3.28.3`，`ninja 1.11.1`，Python 3.12.3。日志：`toolchain_install.log`（首轮 LLVM 编译完成，cctools 因 Windows CRLF shebang 失败）+ `toolchain_install_stage2.log`（LF 修复后 `toolchain ready` 成功）。 |

工具链执行中的环境坑（已解决，非设备操作）：
1. WSL 直连 GitHub 极慢/间歇 TLS 失败：改为宿主机预取/pinned tarball，再以 tar/种子复制到 WSL ext4；LLVM 使用 codeload tarball（SHA/大小可查 `.cache/toolchain-mirrors/`，仅 `.cache`）。
2. Git for Windows 检出为 CRLF：对 feed、子模块、XNU 工作树执行了 LF 规范化（`fix_feeds_crlf.sh`、`fix_toolchain_crlf.sh`、`install_sheng_submodules.sh`）；XNU 工作树保留补丁内容仅转 LF（剩余 CRLF=0）。
3. LLVM 头文件/编译器运行时/Python 包均来自锁定的本地源码镜像；`bootimg` 压缩用的 `TianoCompress` 取已有 `uefi-iceland/Mu_Basecore/.../Linux-x86/TianoCompress` 放入 feed `BaseTools/Source/C/bin/` 供 `ramdisk.py` 找到（工具，非闭源固件）。

## 2. Phase 2：完成的 WSL 部署

- 目录：`/home/hh/opd2511/unixnu-ws/{UniXNU,UniXNU-iceland,UniXNU-sm8850-common,UniXNU-sheng,NativeMetal,inputs,uefi-iceland->...}`。
- 兼容路径（为 iceland 设备脚本旧布局）：`/home/hh/opd2511/checkouts/{UniXNU,UniXNU-sheng,UniXNU-iceland,UniXNU-sm8850-common,NativeMetal}` 与 `/home/hh/opd2511/inputs` 均为指向 `unixnu-ws` 的符号链接。
- 所有 WSL git 仓库 `core.autocrlf=false`、工作树干净（除 `UniXNU-iceland` 的 OPD2511 预期改动和 `UniXNU` 的两个 Linux arm64e 兼容补丁，见 `opd2511_iceland.patch` / `opd2511_unixnu_linux_compat.patch`）。
- 日志：`wsl_probe.log`、`setup_ws.log`、`install_refs.log`、`fetch.log`、`tree.log`、`status.json`、`fix_feeds_crlf.log`。

## 3. Phase 3：证据、`sm8850.dtsi`、审计与 SoC/设备补丁

### 3.1 关键取证偏差（必须终审知悉）
- **`evidence/dtree.tar` 不是完整设备树归档**：`tar -tvf` 只有一个成员 `device-tree -> /sys/firmware/devicetree/base` 的符号链接，0 字节数据；整个文件 1536 B，SHA-256 `0b619022...e9204`。因此不能按指导书字面“每个寄存器从 `dtree.tar` 核对”。完整日志：`handoff/logs/evidence_provenance_check.txt`、`handoff/sm8850_dts_audit.md` §1。
- OPD2511 本地证据：`evidence/device-dt.txt`（`model=Qualcomm Technologies, Inc. Canoe MTP,iceland`，`prjname=25926`，`serialno=<REDACTED_OPD2511_SERIAL>`，`device_info.ddr_info=6|8|1|5|12`，内存 20 段、reserved-memory 67 节点：52 有 `reg`/15 无 `reg`、chosen）、`evidence/device-iomem-cmdline.txt`（`/proc/iomem` 457 行、`MemTotal:11716172 kB`）。仅覆盖内存/保留区/GIC/UART/UFS/GPU 等物理区间，不含 `/cpus`、`/timer` 等全部 DT 原文。
- **`out/dtb_from_img.bin` 不是 OPD2511 证据**：重新验证其为 `out/Mu-iceland.img` payload 中 gzip 流后的 1,848,213 B 尾部（hash 一致 `a2760cee...1a77`），其 model 为 `Canoe MTP,iceland-O`、`prjname=25927`、`serialno=<REDACTED_REF_SERIAL>`，来自 iceland 参考镜像。反编译仅作同 SoC 交叉参考，存 `handoff/logs/device_tree_runtime.dts`，**未用于宣称 OPD2511 本机实测**。
- 辅助 OPD2511 早期 ADB 取证文本（非本次执行、来自旧 scratch，只读副本）：`handoff/logs/evidence_opd2511_aux_adb_dt_values.txt`（188 行：GIC reg/stride、UFS reg、UART stdout、timebase 等）。标记为 `[L2]`：项目 `evidence/` 之外的本地历史记录。

### 3.2 实际写出的 `UniXNU-sm8850-common/`（纯文本 7 文件）
`soc.toml` 175 B、`configs/sm8850.config` 300 B、`dts/sm8850.dtsi` 7254 B、`README.md` 1837 B、`patches/xnu-12377/series` 1372 B、`patches/xnu-12377/sheng-platform-power.patch` 399 B、`patches/xnu-12377/ptrauth-string-discriminator.patch` 2024 B。完整副本在 `handoff/sm8850-common/`。

- `soc.toml`：`schema_version=2`，`name="sm8850"`，`description="Qualcomm SM8850P (CanoeP / Snapdragon 8 Elite Gen 5)"`，`components.include=["ArmCpu","ArmDTPlatform"]`（不含 Adreno740/QcomIris/NativeIOA2Audio；上游 `profiles.py:72-74` 的组件选择已人工核对）。
- `sm8850.config`：仅 `CONFIG_XNU_NATIVE_ADRENO=y`（与 sm8550 模板同；device bringup 配置最后覆盖为 `n`）。
- `sm8850.dtsi`：含指导书要求的 root、8-core `/cpus`（6×E+2×P，MPIDR `0/0x100/0x200/0x300/0x400/0x500/0x10000/0x10100`，`unixnu,cluster-type E/P`）、`/psci`、`/timer`（PPIs 13/14/11/10）、`/soc@0`、`gic`、`serial@a9c000`、`ufsphy_mem`、`ufshc`（4 段 reg + SPI 0x109）、`gpu@3d00000`、`gmu@3d37000`、`gpu_smmu: iommu@3da0000`（GPU/GMU/SMMU 的 reg/interrupts/iommus 均列于审计）。
- `dts/iceland.dts` OPD2511 差异：`memory@8c0000000 reg` 从 `0x08 0xc0000000 0x03 0x00000000`（12 GiB）改为 **`0x08 0xc0000000 0x02 0x00000000`**（8 GiB，覆盖 `0x8c0000000..0xaffffffff`）；`model="OPPO Pad 5 Pro (OPD2511 / OP6546L1, 12 GB + 256 GB)"`；注释标注适配 OPD2511；**`compatible` 原样保留**（`oneplus,opd2513` / `oneplus,iceland` 等）。`board.toml` 保留 `owned_memory_size="0x180000000"`（6 GiB）不变。
- 低段 DMA 无冲突证明：52 个带 `reg` 静态 reserved 节点与 `0xac000000:0x00100000`、`0xb0000000:0x08000000` 交集均为 0；两窗口均被 OPD2511 `a6400000-c3dcffff : System RAM` 完整覆盖，`/proc/iomem` 内无其他保留/内核子区间；解析与结果见 `handoff/tools/check_dma_overlap.py`、`handoff/logs/dma_reserved_overlap_check.txt`（`BOTH_DMA_WINDOWS_OK`）。15 个无 `reg` 的动态池无固定区间可重叠；`device-dt.txt` 共 67 节点，指导书“21 个”是 iceland.dts 手写 `no-map` 子集，已在审计说明。
- 审计覆盖：`handoff/sm8850_dts_audit.md` 逐项列出 `[L]/[L2]/[R]/[X]` 来源、原始值、行号；**`[X]` 项（timer PPIs、serial IRQ 0x343、GPU 第二中断/cx_dbgc/qdss、GMU 第二窗口/中断/兼容串、GPU-SMMU 26 个 IRQ 等）明确标为仅同 SoC OPD2513 参考、未完成 OPD2511 本机证据闭环。** 未照抄任何 `sm8550.dtsi` 数值。
- DTS 编译：`handoff/logs/dtc.log`，`CPP_EXIT=0 DTC_EXIT=0`，0 error；1 条 `unit_address_vs_reg` warning（`/soc@0` 为匹配 `iceland.dts` stdout-path 保留，已分析可忽略，ADT 导出按 `unixnu,adt-name` 节点计算 `/arm-io`）；test DTB 5879 B，SHA-256 `172e85c6cd7085c71c802e11a2be944b00290cda0a2327fbbd0c2122a5afb5f2`。

### 3.3 SoC 级补丁逐项解释（`sm8850-common/patches/xnu-12377/series`）
1. **`sheng-platform-power.patch`（保留，必要前置）**：内容与 `UniXNU-sm8550-common@507be685` 的补丁一致（LF 化），在 `bsd/kern/bsd_init.c` 的 `bsd_bufferinit()` 后加入 `#if defined(XNU_SHENG_PMGR)` 下 `sheng_pmgr_run()`。`opd2511_bringup_defconfig` 未启用 `CONFIG_XNU_SHENG_PMGR`，因此编译为空操作，**不接管/不冲突** `IcelandPlatformPower.cpp` 的 `PE_halt_restart` PSCI hook。它的必要性由真实失败证明：若不加入，OS 层 `zzz-boot-progress.patch` 需要此 `#if` 上下文，会在 `bsd_init.c:778` reject（见 `build_kernel_full_attempt1.log` / `attempt2.log`）。
2. **`native-smp-secondary.patch`（有意省略）**：上游 `UniXNU@5bb4488` 已包含 `arm64-aff2-mpidr-and-16cpus.patch`，已将 BCM2837 `MAX_CPUS` 提到 16、`ml_get_cpu_number()` 掩码含 `MPIDR_AFF2/AFF1/AFF0`、`reset_vector` 用 AFF0..AFF2 索引；旧 SM8550 `MAX_CPUS=8` 版本冗余且可能回归当前 16 槽布局。
3. **`ptrauth-string-discriminator.patch`（新增 SoC 兼容补丁）**：来由 `UniXNU-mondrian@dbef68d` 同名补丁（LF 化、内容未改）。Apple clang 的 4 参数 `__ptrauth(..., "authenticates-null-values")` 在 pinned upstream LLVM 24.0.0git 报 `__ptrauth qualifier must take between 1 and 3 arguments`；该补丁用 `#ifdef __apple_build_version__` 保留 Apple 拼写，其余编译器回退三参数；仅影响 `libkern/os/base.h` 与 `IOKit/IOCircularDataQueueImplementation.h`（ucred.cr_label 等）。无此补丁时 archive-11 的 `NativeHidInput.cpp` 编译失败（`native_hidinput_clang_crash.log` 栈顶）。
4. 设备级 `UniXNU-iceland/patches/xnu-12377` 适配（见 `opd2511_iceland.patch`）：
   - `iceland-4k-39bit-va.patch`：上游 `arm64-bcm2837-16k-option.patch` 在 `pmap.c pmap_bootstrap()` 插入 `XNU_ARM64_16K_PAGES` 块，导致原 hunk `bsd/kern...@@ -2283` 上下文不匹配（`build_kernel_full_attempt2/3.log`）。仅重基该 hunk（包含上游插入块为上下文，保留 `pmap_pt_attr_4k_kern` 逻辑），其余未改。
   - `iceland-arm64e-ptmf-workloop.patch`：上游 `arm64e-workloop-active-eventsource.patch` 在 `IOWorkLoop::eventSourcePerformsWork` 插入 `#if __has_feature(ptrauth_member_function_pointer_type_discrimination)` 分支，导致原 hunk line 707 失败（`xnu_patch_dryrun` 首次）；用 GNU patch `-F3` 重放后导出最小 git diff，保留原 `ptrauth_calls` 四参数 guard 逻辑，重基后 0 reject。
   - `iceland-wifi-association-event.patch`：设备级文件与上游 `patches/xnu-12377/native-wifi-association-event.patch` **逐字节相同**（同内容已由 `arch:patches/xnu/series` entry 78 应用），从设备 `series` 去重删除，避免重复应用 reject；原文件仍在仓库中不被引用。
   - 其余 `iceland-board-ufs-pac.patch`、`iceland-early-panic-diag.patch`、`iceland-darwin26-lockdown-sysctl.patch`、`iceland-block-descriptor-pac.patch`、`iceland-ufs-part-read.patch`、`iceland-wifi-dma-normal-nc.patch` 内容未改。
5. 最终选定补丁层计数：**arch 89 + soc 2 + os 79 + device 8 = 178**（`status.json` `patch_order` 长度 178；`handoff/logs/xnu_patch_dryrun.log` 临时树全量预演 `ALL_PATCHES_APPLY_CLEAN 178`；最终 build_kernel.log 也按此序列应用）。

### 3.4 `iceland` 外设 DT 依赖核查
全文 grep `fromPath` / `getProperty` / `IOServiceMatching` / `compatible` / DT 路径名后：设备驱动实际直接读取的 DT 路径是 `/chosen` 属性（`unique-chip-id`、`ephemeral-storage`、`display-scale`、`display-rotation`）、`/arm-io/bluetooth`（以及 `iceland.dts` 自有 `wlan`/`bluetooth` 根节点），以及 `&ufshc`/`&ufsphy_mem`（`iceland.dts:160-166`）；`IcelandLegacyDisplayProbe.cpp` 在 `/arm-io` 上挂 `gop-display` nub。未发现还需要其他 SoC 节点的直接 DT 查找（UFS/GPU/PCIe/QUP/SPMI/SCMI 地址在 `package/` 硬编码或经 ADT 组件；相关硬编码作为 `[R]` 来源列于审计）。`iceland.dts` 根 compatible 保留不动以免驱动匹配失效。

## 4. Phase 4：配置、IPSW、补丁与内核编译

### 4.1 配置 / fetch / status / tree / porting-record
- `./unixnu defconfig iceland_macos_defconfig -D ../UniXNU-iceland`：exit 0（`defconfig.log`），生成 `/home/hh/.../out/iceland/macos-27.3-26C5035r/iceland_macos/.config`。
- `./unixnu fetch -D ../UniXNU-iceland`：exit 0（`fetch.log`）；9 个外部 git 源从宿主机固定缓存注入，写入/保持 `UniXNU-iceland/unixnu.lock`，未访问设备。
- `./unixnu status --json`：exit 0，`status.json` 确认 `profiles.soc=~/opd2511/unixnu-ws/UniXNU-sm8850-common`，四层 `patch_series` 全解析；最终为 `opd2511_bringup_defconfig` 状态、178 patches、12 components。`status_iceland_macos_defconfig.json` 保留完整 iceland 配置状态。
- `./unixnu tree -D ../UniXNU-iceland`：exit 0（`tree.log`）。
- `python3 scripts/porting-record.py check --device ../UniXNU-iceland`：exit 0，`iceland: 13 structured areas checked`（`porting_record_check.log`）。

### 4.2 IPSW（按需、绝不整包下载）
- `ipsw_info.log`：`macos-27.3 (26C5035r) k114cap remote`，profile IPSW Apple CDN；`KernelCache` 远端条目 32,709,948 B（`kernelcache.release.mac17j`）。
- `ipsw_fetch.log`：`./unixnu ipsw fetch KernelCache -D ../UniXNU-iceland` exit 0；输出 `/home/hh/.../out/ipsw/26C5035r/kernelcache.decompressed`，大小 124,518,400 B，SHA-256 `d1003b5143ffd88439b4d45b6017f587171cfe6855660bed05370a2ea5db9fe9`，与 `profiles/os/macos-27.3-26C5035r/profile.toml` `kernelcache_sha256` 完全匹配。未下载完整 IPSW；未执行任何 ADB/设备操作。

### 4.3 完整 `iceland_macos_defconfig` 失败记录（未篡改原配置）
- 首次补丁失败：`zzz-boot-progress.patch` reject at `bsd_init.c:778` → 加入 `sheng-platform-power.patch` 后通过（`build_kernel_full_attempt1.log`、`attempt2.log`）。
- 第二次：`iceland-4k-39bit-va.patch` reject at `pmap.c:2283` → 重基后通过（`attempt2/3.log`、`xnu_patch_conflict_context.log`、`xnu_patch_dryrun.log`）。
- 第三次：设备 `iceland-arm64e-ptmf-workloop.patch` `IOWorkLoop.cpp:707` reject → 重基后通过。
- 后续环境类问题（均属离线工具链/布局，不改变 `iceland_macos_defconfig`）：
  1. LLVM 内网镜像/pinned clang 构建：CRLF 导致 cctools `./configure` ENOENT → LF 修复后续跑成功；
  2. WSL 内 GitHub 拉取 DriverKit/DriverKit-crypto/TrustCache 头文件缓慢 → 宿主机预取 26 个 `.h`，写入 `.cache/sources` 清单并用官方 `prepare-xnu-source.py` 离线验证（`evidence_provenance_check.log`/`toolchain logs`）；
  3. `libcc_kext.a` 最初为 arm64 → 按 `prepare-xnu.py` 修复为跟随 `UNIXNU_XNU_ARCH=arm64e`/`UNIXNU_IOS_VERSION=27.0`（`opd2511_unixnu_linux_compat.patch`）；
  4. `firehose`、`availability` 的 CRLF shebang → 全量 feed LF 修复；
  5. 补齐 8 个 `UniXNU-sheng` 子模块（`ShengHidInput` 等）与 `~/opd2511/checkouts`、`~/opd2511/inputs` 兼容链接；
  6. 全量编译已成功通过 XNU bootstrap、archive-01..10（corecrypto×2、ArmDTPlatform、ArmCpu、SoftwareAES、AES bindings、libpthread、RamBlock、AppleKeyStoreState、IcelandSourceStorage/ShengUfs）。
- **最终阻塞（完整配置）**：archive-11 `build-iceland-legacy-display.py` 编译触控依赖 `NativeHidInput.cpp` 时，本机缺少闭源 macOS SDK 头文件 **`IOKit/graphics/IOGraphicsTypes.h`**（`build_touch.py` 要求 `ICELAND_MACOS_SDK` 或 `~/droidvm-build/macos/toolchains/sdks/MacOSX26.1.sdk`，均不存在；`fakeroot`/xnu-work 中亦无此 SDK 头）。触发 fatal 后 clang 解析层继续触发 `RecordLayoutBuilder.cpp:3439` 断言，完整原始输出见 `handoff/logs/native_hidinput_clang_crash.log` 与 `handoff/logs/build_kernel_full_attempt14_macos_sdk.log`。
- **未改动 `iceland_macos_defconfig`**；按指导书降级新建 `UniXNU-iceland/configs/opd2511_bringup_defconfig`：
  - 保留：core XNU 配置（arch common）、ArmDTPlatform/ArmCpu/SoftwareAES、CoreCrypto/Pthread source bootstrap、DT panic/rawdump region、IcelandUfs/SourceStorage/NativeRamBlock/Owner root audit+trust、GopFramebuffer 组件选择（board.toml `components.include` 保留），以及 `CONFIG_XNU_NATIVE_UFS=y`、`CONFIG_XNU_SOURCE_STORAGE=y`、`CONFIG_XNU_NATIVE_RAM_BLOCK=y`。
  - 关闭：`CONFIG_XNU_NATIVE_LEGACY_DISPLAY=n`、`CONFIG_XNU_NATIVE_ADRENO=n`；`OWNER_CACHE_MOUNT/CACHE_STARTUP/UNION_SYSTEMOS/BOOT_MANIFEST/DATA_MOUNT=n`（避免缺 Data seed 的启动挂载）。两个设备 archive 脚本（`build-iceland-legacy-display.py`、`build-iceland-adreno840.py`）在主函数开头检查 `XNU_NATIVE_LEGACY_DISPLAY`/`XNU_NATIVE_ADRENO`，配置关闭时打印 skipped 并 exit 0；完整配置时仍照旧构建。
- **XNU Linux arm64e 构建兼容补丁**（UniXNU 工作区，`handoff/opd2511_unixnu_linux_compat.patch`）：
  - `scripts/unixnu/kernel.py`：`CCC_OVERRIDE_OPTIONS` 追加 `+-Wno-overriding-option`（archive replay + `-Werror` 时阻止 warning 变 error）；`DARWIN_TRIPLE`/`UNIXNU_SDK_VERSION` 从所选 OS profile `ios_version` 取（macOS 27.3 → `arm64-apple-ios27.0`，不再固定 17.0），避免 ArmDTPlatform 部署版本检查 `(2,1114112)` vs `(2,1769472)` 失败（`build_kernel_attempt9.log`）。
  - `scripts/linux/prepare-xnu.py`：compiler-rt `libcc_kext.a` 构建跟随 `UNIXNU_XNU_ARCH`/`UNIXNU_IOS_VERSION`（arm64e/27.0），不再固定 arm64。
- **最小 bringup 链格式与弱符号**：`arm64e` 最低诊断内核用 `XNU_EXTRA_LD_ARCHIVES` 注入 `tree/build/bringup-stubs/libBringupStubs.a`（源 `handoff/stubs/opd2511_bringup_stubs.c`，arm64e 对象；只定义 upstream weak_import 的保守链接桩：`arm64_platform_idle_enter/resume_hook = NULL`、`native_legacy_panel_off = 0`、`sheng_system_sleeping = 0`、`sheng_sched_has_active_gpu_render() -> false`、`native_gpu_addon_stage = 0`；`native_ufs_store_readv()` 为顺序调用真实 `native_ufs_store_read()` 的正确回退（返回非零=成功）。这些是**诊断内核链接桩**，不冒充真实显示/GPU/WiFi/电源驱动；完整外设构建不满足时需补齐）。
- 最终最小 build：
  - `handoff/logs/build_kernel.log`：exit **0**；`handoff/logs/build_kernel.exit` = `0`。之前各次失败/部分日志以 `build_kernel_*attempt*.log` 保留供审计。
  - 最终 kernel：142,147,584 B，SHA-256 **`c3d4ed3fb18e15e7b51ec2425d3c7bda09af306e40884cddd9615c94d11894e4`**；`file`: `Mach-O 64-bit arm64e (caps: PAK00) filetype=12`；`llvm-objdump --macho --private-header`: `MH_MAGIC_64 ARM64 E (0xc0) FILESET 94`。已复制到 `out/OPD2511-Stage3-kernel.macho`（允许目录 out）。
  - 更早一次 bringup（owner data 仍启用）成功产物 SHA `70b31bc9...` 被保留在 `/var/tmp/kernel_ownerflags_70b31bc.macho`，不是最终交付，最终以 `c3d4ed...` 为准。

## 5. Phase 5：离线 payload、候选 boot.img、刷写草稿

### 5.1 最小诊断 payload
- 未直接运行 `./unixnu build payload` 的 CLI 路径，因为其在 `runtime.prepare()` 中会为缺失的 Data seed 调起远端 IPSW OS 镜像/ macOS `hdiutil` 流程（本机无 `trust_cache`/`data_ramdisk`/`gpu_addon`/macOS runtime 工具；应避免下载/生成 128 GiB seed）。改用 `handoff/tools/build_min_payload.py` 直接调用**官方** `unixnu.payload.build()`/`begin_build()`/`finish_build()`；在内存中把 `[payload].kernel_args` 设为指导书最小早期诊断行：
  `-v serial=3 debug=0x14e vc-text=1 opd2513-panic-reboot=1`
  并传诊断用非生产 `--unique-chip-id 0123456789ABCDEF`（仅用于 ADT 生成；非设备真实 chip ID/密钥）。
- 结果（`payload_build.log`，`PAYLOAD_EXIT=0`）：`payload.img` 209,715,200 B（200 MiB），SHA-256 `85126f25cd56393dcd042ac883337c91ae281f302f11b5ac87f30e3612a28947`；`payload.json`：`kernel_args` 为上述最小行，`panic_screen=true`（官方 `patch-xnu-entry-probe.py --panic-screen` 改写副本 kernel，`payload_kernel_sha256=7e929373...`，`adt_sha256=863c4568...`），`trust_cache_sha256=null`、`gpu_addon_sha256=null`、`data_ramdisk_sha256=null`、`hardware_tested=false`。
- 缺失项：trust cache bundle、Data ramdisk seed（`data.dbr`/`skip_setup`）、GPU addon、完整 macOS runtime/GPU/外设负载、macOS SDK 头文件（故无完整外设构建与 `skip_setup`）；本 payload 仅供早期诊断，不具备 macOS 桌面启动条件。

### 5.2 候选 `OPD2511-Stage3-Candidate.img`
- 首次用默认 raw ramdisk 打包得到 211,156,992 B（kernel gzip + 200 MiB FAT）；超过 OPD2511 `boot_b` 96 MiB(100,663,296 B)，已识别为不可刷入候选并保留证据 `logs/boot_raw_211m.json`、`logs/bootimg_raw_attempt1.log`。
- 复合本地 `uefi-iceland/UniXNUPkg/Driver/UniXNURamDiskDxe/UniXNURamDiskDxe.c` 支持 `UNXNFAT1` 1 MiB Tiano 压缩块；在 `board.toml` 增加：
  ```toml
  [bootimg.image]
  ramdisk_compression = "uefi-chunks"
  ```
  （对 OPD2511 96 MiB boot 分区必要；`iceland.toml` 仅给 header_version=4）。使用官方 `./unixnu bootimg` + `uefi-iceland/Build/icelandPkg/RELEASE_CLANGPDB/FV/SILICIUM_UEFI.fd` + `hardware.dtb` + `payload.img` + `TianoCompress`（来自既有 Mu_Basecore/Kits）离线重打包。
- 最终交付：`handoff/OPD2511-Stage3-Candidate.img`，**41,566,208 B**（约 39.64 MiB，≤ 96 MiB），SHA-256 **`92c8a677a65f64a367c2abe9dcd29df3872dad804209631a7ad4232ce61d5822`**；`handoff/boot.json`：`ramdisk_encoding="uefi-chunks"`、`ramdisk_bytes=40121792`、`ramdisk_decoded_bytes=209715200`、`header_version=4`、`dtb_sha256=172e85c6...`、`fd_sha256=58e01899...`、`shim_bytes=224`、`hardware_tested=false`；官方 `bootimg.verify()` 已解包回读 gzip/FD/DTB/ramdisk 全部一致（`bootimg.log`/`bootimg.console.log` `BOOTIMG_EXIT=0`）。`file` 结果：`Android bootimg, kernel (0x26435c0)`。
- 明确：**该镜像是未上机、缺 trust/data/GPU runtime 的最小诊断候选，不可当作可启动完整 macOS 的成品，也未被刷入任何分区。** `out/Mu-iceland-UNIXNU.img` 保持不变（SHA `7644a8ac...`）。

### 5.3 `flash_boot_b_tries1.ps1.draft`（只写草稿，未执行）
文件：`handoff/flash_boot_b_tries1.ps1.draft`，PowerShell AST 语法检查 `PS1_PARSE_OK tokens=865 errors=0`（`check_ps1_syntax.ps1`，未运行脚本）。**默认有 `-IHaveHumanApproval` 开关与 `.draft` 后缀双重防误运行**；绑定最终候选 SHA-256 `92c8...`、大小 41,566,208 B。逐条安全不变式：
1. 仅读取 preflight：`ro.boot.slot_suffix == "_a"`、AIDL `getActiveBootSlot()==0`、`isSlotMarkedSuccessful(0)==1`（AIDL transaction 7 i32 0）、`getSnapshotMergeStatus()==0`（transaction 4），ADB device 存在，`boot_b` 必须解析到 `/dev/block/sde56`；任一失败立即 throw（解析失败 fail-closed）。
2. 写入仅 `/dev/block/by-name/boot_b`（固定 `readlink -f` 校验 sde56）且仅在该分区写候选 payload；不触碰 `boot_a`/`init_boot*`/`vbmeta*`/`uefi*`/`recovery*`/`vendor_boot*`/`super`/`userdata`；写后 `sha256` 回读校验。
3. `boot_b` 写/哈希验证后，**切槽只调用官方 AIDL**：`service call android.hardware.boot.IBootControl/default 9 i32 1`（setActiveBootSlot(1)）；随后读 `getActiveBootSlot()==1` 确认切槽成功。
4. 之后才从 `/dev/block/sde` LBA1 5 扇区及末 5 扇区读取 GPT；Python 校验 primary/backup sig、header CRC32、partition array CRC32、primary/backup entries 一致、entry #55 名 `boot_b`、`attr54 == 0x3f`；仅将 entry #55 的 1 字节 `0x3f→0x0f`（tries=1），并断言只有该字节变化；重算 entries CRC 与 primary/backup header CRC（先清 header CRC 字段再 crc32）后写入新 5 扇区镜像。
5. 仅把 primary/backup 5 扇区窗口写回 `sde` 并对齐 seek=1 / seek=TOT-5；`sync` 后再次从 sde 回读两窗口并校验主/备 header CRC、entries CRC、entries 一致、`attr54==0x0f`、回读字节与已签名补丁缓冲完全一致；清理远端临时文件。**不自动 reboot**（留给终审/人工决定）。

## 6. 交付物清单（handoff/）

- `handoff/REPORT.md`（本文件）
- `handoff/sm8850-common/`（完整源码副本 7 文件：`soc.toml`、`configs/sm8850.config`、`dts/sm8850.dtsi`、`patches/xnu-12377/*`、`README.md`）
- `handoff/sm8850_dts_audit.md`（逐项取证表、证据缺口、DMA 零冲突证明、dtc 结果）
- `handoff/opd2511_iceland.patch`（UniXNU-iceland 工作副本全量 diff：board.toml、configs/opd2511_bringup_defconfig、dts/iceland.dts、两个 archive 脚本开关、两设备补丁重基、series 去重）
- `handoff/opd2511_unixnu_linux_compat.patch`（UniXNU Linux arm64e 两文件兼容补丁，额外审计附件）
- `handoff/phase1_firmware_manifest.txt`（Phase 1 已有清单，未改）
- `handoff/OPD2511-Stage3-Candidate.img` + `handoff/boot.json`
- `handoff/artifacts_sha256.txt`（kernel/payload/dtb/candidate 哈希、Mach-O 检查、输入哈希）
- `handoff/flash_boot_b_tries1.ps1.draft`（未执行；AST 语法通过）
- `handoff/logs/`：`status.json`、`status_iceland_macos_defconfig.json`、`tree.log`、`dtc.log`、`ipsw_info.log`、`ipsw_fetch.log`、`build_kernel.log`、`build_kernel.exit`、`payload_build.log`、`bootimg.log`、`bootimg.console.log`、`xnu_patch_dryrun.log`、`xnu_patch_conflict_context.log`、`dma_reserved_overlap_check.txt`、`evidence_provenance_check.txt`、`porting_record_check.log`、`toolchain_install*.log`、失败尝试 `build_kernel_*attempt*.log`、`native_hidinput_clang_crash.log` 等
- `handoff/stubs/opd2511_bringup_stubs.c`、`handoff/tools/*`（复现/取证脚本）
- 二进制项目副本（只放允许的 `out/`）：`out/OPD2511-Stage3-kernel.macho`、`out/OPD2511-Stage3-min-payload.img`、`out/OPD2511-Stage3-hardware.dtb`

## 7. 未解决事项 / 终审前必须处理

1. **证据红线风险（最高）**：`evidence/dtree.tar` 是符号链接 tar，不是完整 DT；`sm8850_dtsi` 的 `[X]` 项未经 OPD2511 本机完整 DT 核对。终审标准字面要求“每个寄存器/中断号均在 `dtree.tar` 核对”，因此 Phase 3 只能 **PARTIAL / 待补证**。需要重新离线采集 OPD2511 完整 `/proc/device-tree` 归档后逐项复核（特别是 timer PPIs、serial IRQ 0x343、GPU/GMU/SMMU 中断与备用 reg 窗口），本次遵守红线未连接设备所以不能替其采集。**未闭环前禁止刷机。**
2. **完整外设配置未编译**：缺少 macOS SDK 的 `IOKit/graphics/IOGraphicsTypes.h`，`iceland_macos_defconfig` 在 archive-11 LegacyDisplay/Touch 失败；完整 Adreno840/显示/触控/音频/Wi-Fi/BT 外设未验证。最小诊断内核使用 `opd2511_bringup_defconfig` + 上述链接桩，仅覆盖早期启动诊断，不含桌面 GPU/显示/输入/网络/完整电源驱动；`[X]` 和 hardening 待补齐。
3. **payload/候选引导缺失**：无 trust cache bundle、无 Data ramdisk seed、无 GPU addon、无完整 macOS runtime setup；`--unique-chip-id` 为诊断占位 `0123456789ABCDEF`；`panic_screen=true`、`hardware_tested=false`；候选镜像只适合最终人工审核后的受控试验，不应视为 macOS 可用系统镜像。
4. **真机未测试**：全程遵守离线红线，未执行任何 adb/fastboot/刷写/重启；所有引导成功、df、UI、外设均未验证。
5. **未解决报错尾部**：完整 config 最后失败的关键 tail（详见 `handoff/logs/native_hidinput_clang_crash.log`）：
   ```
   In file included from .../NativeHidInput.cpp:8:
   In file included from .../build/native-legacy-display/touch/include/IOKit/hid/IOHIDDevice.h:33:
   In file included from .../IOKit/hid/IOHIDKeys.h:29:
   In file included from .../IOKit/hidsystem/IOHIDParameter.h:40:
   .../IOKit/hidsystem/IOHIDTypes.h:41:10: fatal error: 'IOKit/graphics/IOGraphicsTypes.h' file not found
   clang-24: .../RecordLayoutBuilder.cpp:3439: Assertion `!D->isInvalidDecl() && "Cannot get layout of invalid decl!"' failed.
   clang-24: error: clang frontend command failed due to signal
   clang-24: note: diagnostic msg: Error generating preprocessed source(s).
   ```
   其后 50 行 clang 栈帧已原样保存在 `handoff/logs/native_hidinput_clang_crash.log`（20,811 B）；构建驱动最后 50 行在 `handoff/logs/build_kernel_full_attempt14_macos_sdk.log`；这些是完整 `iceland_macos_defconfig` 的未解决项，不是最终 bringup 成功日志（最终 `build_kernel.log` 退出码 0）。
6. **`out/dtb_from_img.bin` 非本机证据**：已确认来自 `Mu-iceland.img`（OPD2513）；仅用于交叉审计，不得作为 OPD2511 实测依据；`handoff/logs/device_tree_runtime.dts` 为同 SoC 参考反编译。
7. **工具链本地修改**：`opd2511_unixnu_linux_compat.patch`（UniXNU 两文件）与 `handoff/stubs/` 是离线可复现构建必需；如终审要求零修改上游，应把这些作为环境准备步骤复核或在后续设备仓库化。
