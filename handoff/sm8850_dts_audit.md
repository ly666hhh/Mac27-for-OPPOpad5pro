# OPD2511 `sm8850.dtsi` 硬件地址 / 中断 / MPIDR 取证审计

> 审计对象：`handoff/sm8850-common/dts/sm8850.dtsi`（WSL 工作副本 `~/opd2511/unixnu-ws/UniXNU-sm8850-common/dts/sm8850.dtsi`）
> 审计日期：2026-12-19（Asia/Shanghai）
> 结论先行：**没有编造或照抄 `sm8550.dtsi` 的寄存器/中断数值；但本机证据包不完整，无法对全部条目给出“OPD2511 本地实测已核对”结论。** 下文逐项标注 `[L]`、`[L2]`、`[R]`、`[X]` 四类来源；其中 `[L]/[L2]` 是 OPD2511 本地证据，`[R]` 是 `UniXNU-iceland@4600ec2` 源码/移植记录，`[X]` 仅为同 SoC（OPD2513）实机运行树交叉参考，**不等价于 OPD2511 本机证明**。终审前必须补齐 OPD2511 完整设备树或人工确认 `[X]` 项；不要仅凭本表刷机。

## 1. 证据完整性与来源偏差（必须先读）

| 证据 | 实测状态 | SHA-256 / 关键内容 | 结论 |
| --- | --- | --- | --- |
| `evidence/dtree.tar` | **仅 1536 B，单个符号链接**（已用 `tar -tvf` 确认） | `0b619022c6f135ac9e3d045a5afa3a56ac45c592611a0817062aa652bf1e9204`；成员 `device-tree -> /sys/firmware/devicetree/base`，size 0 | **不是完整 `/proc/device-tree` 打包**；不含任何属性/节点内容，不能核对任何寄存器或 IRQ。这是指导书 §2 Phase 3 所依赖“核心数据源”的交付缺口 |
| `evidence/device-dt.txt` | 7527 B；本机 OPD2511 `device-tree` 文本摘录（含 NUL） | `93f78b08be7f0b2aff95564c0a45b0cca94990f14c2890b5cbca702c1ce79177`；`model = Qualcomm Technologies, Inc. Canoe MTP,iceland`，`prjname=25926`，`serialno=<REDACTED_OPD2511_SERIAL>` | **OPD2511 本地证据**：可证明 root compatible/model、memory 20 段、reserved-memory 67 节点（52 个带 reg、15 个无 reg）、chosen bootargs。**不包含** `/cpus`、`/timer`、GIC、UART、UFS、GPU 属性 |
| `evidence/device-iomem-cmdline.txt` | 19894 B，2026-12-16T00:57:07 采集，`device <REDACTED_OPD2511_SERIAL>` | `0c3963d75e180ca92b82e36a388e80894115820c75b1f13d0e9eb665f3bd7254` | **OPD2511 本地证据**：`/proc/iomem` 物理区间与冻结 cmdline；用于核验基址/长度（不是 DT 属性原文） |
| `evidence/dt-memory-raw.txt` / `evidence/dt-reserved-raw.txt` | 960 B / 4500 B | `4517f3f7...` / `d22eee73...` | 与 `device-dt.txt` 相同 OPD2511 原始字节的另一种呈现，可交叉检查 memory/reserved-memory；不含 CPU/GIC/UART/GPU |
| 辅助：`scratch/opd2511/evidence/2026-12-15-adb-dt-values.txt` | 188 行 OPD2511 早先只读 ADB 取证文本（不是本次执行产生，本次**未运行任何 adb/fastboot**）；副本见 `handoff/logs/evidence_opd2511_aux_adb_dt_values.txt` | 记录 root GIC reg/stride、UFS reg、UART stdout-path、timebase、GCC 等实测 od 输出 | 标为 `[L2]`：**项目 `evidence/` 目录之外**的 OPD2511 本地辅助记录，仅作交叉证据，不等同于指导书列出的三个来源 |
| `out/dtb_from_img.bin` | 1848213 B 完整 FDT；**不是 OPD2511 证据** | `a2760cee1dbf231d13c80e39137ea11a1aef65a3d48615e1f068c950694a1a77`；本审计重新验证：等于 `out/Mu-iceland.img`（sha256 `f5241bec...031eb`）payload 中 gzip 流之后 1,848,213 B 的尾部；model `Canoe MTP,iceland-O`、`prjname=25927`、`serialno=<REDACTED_REF_SERIAL>` | 来自 OPD2513/iceland 参考 UEFI 镜像，**不能算 OPD2511 本机实测**。反编译文本保存为 `handoff/logs/device_tree_runtime.dts`（源 FDT 仅用于诊断对照，不作提交/刷机输入）。详见 `handoff/logs/evidence_provenance_check.txt` |
| `UniXNU-iceland@4600ec2` 的 `porting.toml`、`package/` | 本地参考仓库固定提交 | `porting.toml:56`（CPU/GIC/timebase）、`:99`（UFS）、`:165`（GPU）；`package/adreno840/*`、`package/power/IcelandPlatformPower.cpp` | `[R]`：同 SoC OPD2513 实机驱动/移植记录；指导书允许的 SoC 同源依据，但仍是**兄弟机型**而非 OPD2511 本机 dump |

**偏差结论**：`evidence/dtree.tar` 不可用，且现有 OPD2511 本地文本证据只覆盖 memory/reserved-memory/chosen；因此 `sm8850.dtsi` 中 CPU MPIDR、timer PPIs、serial IRQ、GPU/GMU/SMMU 的若干属性无法全部由 OPD2511 本地文件逐字节核对。下表中凡 `[X]` 项均明确标出；若终审坚持“全部在 `evidence/dtree.tar` 核对”的字面标准，本阶段只能判 **PARTIAL/BLOCKED（证据不足）**，需先重新离线采集 OPD2511 完整 DT（本次遵守红线未连接设备）。

## 2. CPU / PSCI / timer

| `sm8850.dtsi` 项 | 写入值 | 证据来源与原始值 | 判定 |
| --- | --- | --- | --- |
| `/cpus/#address-cells`, `#size-cells` | `<2>`, `<0>` | `[X]` `runtime.dts:127-129`（`#address-cells = <0x02>`, `#size-cells = <0x00>`）；标准 two-cell MPIDR 绑定 | 格式值，非硬件地址 |
| `/cpus/timebase-frequency` | `19200000` (`0x124f800`) | `[L2]` `2026-12-15-adb-dt-values.txt:69-73`：`clock-frequency` od 输出 `00f82401` → 0x0124F800；`[R]` `porting.toml:56` “19.2 MHz timer”；`[X]` `runtime.dts` timer `clock-frequency = <0x124f800>` | **OPD2511 本地辅助实测 ✔** |
| `cpu@0 reg` | `<0x00 0x0000>` | `[R]` `porting.toml:56`：“6x M (MIDR 0x512f0021, MPIDR 0x000..0x500) + 2x P (MIDR 0x513f0021, MPIDR 0x10000..0x10100)”；`[X]` `runtime.dts:131-275` 逐核 `reg` | OPD2511 本地无 `/cpus` 摘录；同 SoC 记录一致但 **未本机核对** |
| `cpu@100 reg` | `<0x00 0x0100>` | 同上 | 同上 |
| `cpu@200 reg` | `<0x00 0x0200>` | 同上 | 同上 |
| `cpu@300 reg` | `<0x00 0x0300>` | 同上 | 同上 |
| `cpu@400 reg` | `<0x00 0x0400>` | 同上 | 同上 |
| `cpu@500 reg` | `<0x00 0x0500>` | 同上 | 同上 |
| `cpu@10000 reg` | `<0x00 0x10000>` | 同上 | 同上 |
| `cpu@10100 reg` | `<0x00 0x10100>` | 同上 | 同上 |
| 每个 CPU `compatible` | `"arm,armv8"` | `[X]` `runtime.dts:133` 等 8 处均为 `"arm,armv8"`；`porting.toml:56` 给出 MIDR 值 | 兼容字符串（非地址）；本机摘录无此项 |
| `enable-method` | `"psci"` | `[X]` 8 个 CPU 均 `enable-method = "psci"`（`runtime.dts:135` 等）；`[R]` `porting.toml:56` PSCI 1.0 SMC | 标准绑定 |
| `unixnu,cluster-type` | 6×`"E"`（cpu0..5），2×`"P"`（cpu6..7） | `[R]` `porting.toml:56` 明确 6×M + 2×P；`UniXNU/scripts/unixnu/devicetree.py:423-428` 只接受 E/P；上游 arch 补丁已把 `MAX_CPU_CLUSTERS` 提到 2 | 由 SoC 拓扑记录推导；不是基址/IRQ |
| `/psci` | `compatible="arm,psci-1.0"; method="smc";` | `[R]` `porting.toml:56` “PSCI 1.0 SMC”；`UniXNU/drivers/ArmCpu/ArmCpu.cpp:844-856` 从 `/psci` 读取 `method`；无 `/psci` 本机摘录 | SoC 驱动记录支持；本机无原文 |
| `/timer` `compatible` | `"arm,armv8-timer"` | `[X]` `runtime.dts:7946-7952` | 交叉参考 |
| `/timer` 四组 PPI `interrupts` | `<1 13 0xff08>, <1 14 0xff08>, <1 11 0xff08>, <1 10 0xff08>` | `[X]` `runtime.dts:7948` 原值 `<0x01 0x0d 0xff08 0x01 0x0e 0xff08 0x01 0x0b 0xff08 0x01 0x0a 0xff08>`。这是 ARMv8 架构固定 PPI（13 secure phys / 14 non-secure phys / 11 virtual / 10 hyp，flags 0xff08=level-low）；`ArmCpu.cpp:151` 用 `kVirtualTimerPpi=27`(=16+11) 进一步一致 | **OPD2511 本地无 `/timer` 属性；未从 `dtree.tar` 核对，标 `[X]` 待确认** |
| `/timer` `clock-frequency` | `<19200000>` | `[L2]` 同 timebase；`[X]` runtime | OPD2511 本地辅助值 ✔ |

## 3. GICv3（`gic: interrupt-controller@17000000`）

| 项 | 写入值 | OPD2511 本地原始证据 | 判定 |
| --- | --- | --- | --- |
| `reg[0]` GICD | base `0x17000000`, size `0x10000` | `[L]` `evidence/device-iomem-cmdline.txt:289`：`17000000-1700ffff : GICD`；`[L2]` adb dt-values `reg` 第 1 对 od：`00000000 00000017 00000000 00000100` → `(0x17000000, 0x10000)` | **本机实测 ✔** |
| `reg[1]` GICR | base `0x17080000`, size `0x200000` | `[L]` 同文件 `:290`：`17080000-1727ffff : GICR`；`[L2]` `reg` 第 2 对 od：`00000000 00000817 00000000 00002000` → `(0x17080000, 0x200000)` | **本机实测 ✔** |
| `redistributor-stride` | `<0 0x40000>` | `[L2]` adb dt-values `redistributor-stride od -An -tx4`：`00000000 00000400`，注释按大端读 `0x40000`；`[R]` `porting.toml:56` “stride 0x40000” | **本机实测（辅助文件）✔** |
| `compatible` | `"arm,gic-v3"` | `[L2]` adb dt-values `interrupt-controller@17000000/compatible` 输出 `arm,gic-v3`；`[X]` runtime | 本机辅助实测 ✔ |
| `unixnu,adt-name` | `"intc"` | `UniXNU/scripts/unixnu/devicetree.py:438-445` 将带此属性的节点导出到 `/arm-io/intc`；`ArmCpu.cpp:526` 读取 `/arm-io/intc` | 软件绑定，非硬件数值 |
| GIC `interrupts`（维护中断） | **未写入** | OPD2513 runtime 有 `<1 9 4>`，但 OPD2511 本地证据未包含，故不填未核对 IRQ；`ArmCpu::mapGic` 不读取 GIC 自身 `interrupts` | 有意省略，避免编造 |

## 4. UART（`serial@a9c000`）

| 项 | 写入值 | 证据来源与原始值 | 判定 |
| --- | --- | --- | --- |
| `reg` | base `0x00a9c000`, size `0x4000` | `[L]` `device-iomem-cmdline.txt:13`：`00a9c000-00a9ffff : a9c000.qcom,qup_uart se_phys` → 长度 0x4000；`[L2]` adb 记录 `stdout-path = /soc/qcom,qupv3_1_geni_se@ac0000/qcom,qup_uart@a9c000:115200n8`、`uart@0xA9C000` | **本机地址/长度实测 ✔** |
| 节点路径 `serial@a9c000` | 直接挂在 `/soc@0` 下，匹配 `iceland.dts:20` 的 `chosen/stdout-path = "/soc@0/serial@a9c000:115200n8"` | `[L]` `dts/iceland.dts:20`（保留原值）+ `[L2]` stdout-path 实测；OPD2513 runtime 实际为 `soc/qcom,qupv3_1_geni_se@ac0000/qcom,qup_uart@a9c000`，本候选按指导书简化为 `/soc@0/serial@a9c000` | 路径为适配项，非地址 |
| `compatible` | `"qcom,geni-debug-uart"` | `[X]` `runtime.dts:25031`（OPD2513）；OPD2511 本机摘录无此属性 | **待本机确认** |
| `interrupts` | `<0 0x343 4>`（SPI 0x343=835，INTID 867） | **仅 `[X]`** `runtime.dts:25034`：`interrupts = <0x00 0x343 0x04>`；OPD2511 本地文件、`porting.toml` 均无串口 IRQ 记录 | **未核对 IRQ；标 `[X]`，终审前不应宣称本机实测** |

## 5. UFS 4.1（`ufsphy_mem` / `ufshc`）

| 项 | 写入值 | OPD2511 本地证据 / 同 SoC 驱动记录 | 判定 |
| --- | --- | --- | --- |
| `ufsphy_mem: reg` | base `0x1d80000`, size `0x2000` | `[L]` `device-iomem-cmdline.txt:36`：`01d80000-01d81fff : 1d80000.ufsphy_mem phy_mem`；`[L2]` adb dt-values ufsphy reg od `00000000 0000d801 00000000 00200000` → `(0x1D80000,0x2000)`；`[R]` `porting.toml:99` | **本机实测 ✔** |
| `ufshc: reg[0]` HC | base `0x1d84000`, size `0x3000` | `[L]` iomem `:37`：`01d84000-01d86fff : 1d84000.ufshc ufs_mem`；`[L2]` adb dt-values 第 1 对 od `00000000 0040d801 00000000 00300000` → `(0x1D84000,0x3000)` | **本机实测 ✔** |
| `ufshc: reg[1]` ICE | base `0x1d88000`, size `0x18000` | `[L]` iomem `:38`：`01d88000-01d9ffff : 1d84000.ufshc ice`；`[L2]` adb dt-values 第 2 对 `(0x1D88000,0x18000)` | **本机实测 ✔** |
| `ufshc: reg[2]` MCQ-SQD | base `0x1da5000`, size `0x2000` | `[L]` iomem `:42`：`01da5000-01da6fff : 1d84000.ufshc mcq_sqd`；`[L2]` adb dt-values 第 3 对注释 `0x1DA5000 len 0x2000`；`[X]` runtime.dts:13144 reg 顺序 `[ufs_mem, ice, mcq_sqd, mcq_vs]` | **本机实测 ✔**（顺序由 `[L2]`+`[X]` 一致确定） |
| `ufshc: reg[3]` MCQ-VS | base `0x1da4000`, size `0x10` | `[L]` iomem `:41`：`01da4000-01da400f : 1d84000.ufshc mcq_vs`；`[L2]` adb dt-values 第 4 对 `(0x1DA4000,0x10)` | **本机实测 ✔** |
| `ufshc: interrupts` | `<0 0x109 4>`（SPI 0x109=265，INTID 297） | `[R]` `UniXNU-iceland/porting.toml:99`：“UFS 4.1 ufshc@1d84000 ... SPI 0x109”；`[X]` runtime.dts:13145 `<0x00 0x109 0x04>`；`iomem` 无 IRQ 信息 | **来自 UniXNU-iceland 实机记录 ✔（非本机 dump）；数值与同 SoC 参考一致** |
| `ufsphy_mem.compatible` | `"qcom,ufs-phy-qmp-v4-canoe"` | `[R]` `porting.toml:99`；`[X]` runtime.dts:12159 | 同 SoC 记录支持 |
| `ufshc.compatible` / `reg-names` | `"qcom,ufshc"` / `ufs_mem,ice,mcq_sqd,mcq_vs` | `[R]` `porting.toml:99`、driver 使用；`[X]` runtime.dts:13143-13146 | 绑定/名称，非地址 |
| `unixnu,adt-name` | `ufshc` / `ufsphy`，标签 `ufshc` / `ufsphy_mem` | `[L]` `iceland.dts:160-166` 使用 `&ufsphy_mem`、`&ufshc`；指导书指定 ADT 名称 | 软件绑定，非硬件数值 |
| `status` | 默认 `"disabled"`；由 `iceland.dts` 的 `&ufsphy_mem/&ufshc` 覆写为 `"okay"` | `iceland.dts:160-166` + 指导书要求 | 配置项 |

## 6. Adreno 840 / GMU / GPU-SMMU（`gpu@3d00000` / `gmu@3d37000` / `gpu_smmu: iommu@3da0000`）

| 节点.属性 | 写入值 | 证据来源与原始值 | 判定 |
| --- | --- | --- | --- |
| `gpu.reg[0] kgsl_3d0_reg_memory` | `0x3d00000`, size `0x40000` | `[R]` `package/adreno840/IcelandGmu.h:16-17`：`IGM_GPU_BASE 0x03d00000ULL`/`IGM_GPU_SIZE 0x40000ULL`；`IcelandGpuBoard.h:17-18`：`IG_GPU_BASE 0x03d00000`；`[X]` runtime.dts:13925 | 驱动源码常量 ✔（非本机 dump） |
| `gpu.reg[1] rscc` | `0x3d50000`, size `0x10000` | `[R]` `IcelandGmu.h:14-15`：`IGM_RSCC_BASE 0x03d50000ULL`/`IGM_RSCC_SIZE 0x10000ULL`；`[X]` runtime.dts:13925 | 驱动源码常量 ✔ |
| `gpu.reg[2] cx_dbgc` | `0x3d61000`, size `0x3000` | **仅 `[X]`** `runtime.dts:13925`（OPD2511 本地无，驱动源码未直接引用此窗口） | **待本机确认** |
| `gpu.reg[3] cx_misc` | `0x3d9e000`, size `0x2000` | `[R]` `IcelandGmu.h:18-19`：`IGM_CXMISC_BASE 0x03d9e000ULL`/`IGM_CXMISC_SIZE 0x2000ULL`；`[X]` runtime | 驱动源码常量 ✔ |
| `gpu.reg[4] qdss_gfx` | `0x11100000`, size `0x80000` | **仅 `[X]`** `runtime.dts:13925`；driver 不使用 | 待本机确认；保留仅为完整 reg 列表 |
| `gpu.interrupts[0] kgsl_3d0_irq` | DTS `<0 0x12c 4>`（SPI 0x12c=300，对应 raw INTID 332） | `[R]` `package/adreno840/IcelandGpuPower.cpp:1142`：`armcpu_spi_attach(332, false, gpuIrq, ...)`；`UniXNU/drivers/ArmCpu/ArmCpu.cpp:1880-1920` 证实参数是 raw GIC INTID（`intid/32` 直接操作 GICD）；SPI 编号 = 332-32=300=0x12c；`[X]` runtime `<0 0x12c 4>` 完全吻合 | **由驱动源码推导并经同 SoC 交叉一致 ✔** |
| `gpu.interrupts[1] cx_host_irq` | `<0 0x50 4>`（SPI 0x50=80） | **仅 `[X]`** `runtime.dts:13921-13922`；driver 只 attach 第 1 个 (`kgsl_3d0_irq`)，未使用第二个 | **未核对 IRQ；标 `[X]`** |
| `gpu.iommus` | `<&gpu_smmu 0 0>, <&gpu_smmu 1 0>` | `[R]` `IcelandGpuPower.cpp:537` `kGpuBank=0,kGpuAsid=2`；`:567-568` `NativeAdrenoGpuContextBringup(..., kGpuBank, kGpuAsid, 0, 0, 1, 1, ...)`，对应 SID 0 与 1（`NativeAdrenoGpuContext.cpp:17-59,237-250` 将 `sids[2]={0,1}` 写入流匹配器）；`[X]` 未在 GPU 节点发现 iommus 属性 | 由驱动源码推导；SID 不是照抄 sm8550（恰好与参考相同但依据为驱动调用） |
| `gmu.reg[0] gmu` | `0x3d37000`, size `0x68000` | `[R]` `IcelandGmu.h:11-12`：`IGM_GMU_BASE 0x03d37000ULL`/`IGM_GMU_SIZE 0x68000ULL`；`IcelandGpuBoard.h:19` `IG_GMU_PAGE 0x03d7d000`（位于其中）；`[X]` runtime.dts:39530 | 驱动源码常量 ✔ |
| `gmu.reg[1] gmu_ao_blk_dec0` | `0x3d40000`, size `0x10000` | **仅 `[X]`** `runtime.dts:39529-39530`（driver 未直接引用此窗口名） | **待本机确认** |
| `gmu.interrupts` | `<0 0x130 4>, <0 0x131 4>`（SPI 304,305） | **仅 `[X]`** `runtime.dts:39526-39527`；driver 用轮询/GMU2HOST 寄存器，不 `armcpu_spi_attach` GMU IRQ | **未核对 IRQ；标 `[X]`** |
| `gmu.iommus` | `<&gpu_smmu 5 0>` | `[R]` `IcelandGpuPower.cpp:164` `kGmuSlot=2, kGmuSid=5`；`:370-371` 传 `kGmuSlot,kGmuSid`；`NativeAdrenoGpuContextBringup` 以 SID 5 建流；`[X]` runtime `iommus = <&kgsl-smmu 0x05 0>` | 驱动源码常量 ✔（与同 SoC 一致） |
| `gpu_smmu.reg` | `0x3da0000`, size `0x40000` | `[L]` `device-iomem-cmdline.txt:49`：`03da0000-03ddffff : 3da0000.kgsl-smmu kgsl-smmu@3da0000`；`[R]` `IcelandGpuBoard.h:15`：`IG_SMMU_BASE 0x03da0000ULL`；`[X]` runtime.dts:26764 | **本机 iomem 实测 ✔ + 驱动一致** |
| `gpu_smmu.interrupts` | 26 组 `<0 SPI 4>`：SPI `0x2a2,0x2a6,0x2a7,0x2a8,0x2a9,0x2aa,0x2ab,0x2ac,0x2ad,0x2ae,0x2af,0x2b0,0x1a6,0x1dc,0x23e,0x23f,0x240,0x241,0x294,0x296,0x299,0x29a,0x29b,0x29d,0x29e,0x2bc` | **仅 `[X]`** `runtime.dts:26770` 原值完整照录（26 个 specifier，flags=0x04）；OPD2511 本地无、`IcelandGpuPower.cpp` 直接改 SMMU 寄存器且不挂接 SMMU IRQ | **未核对 IRQ；标 `[X]`** |
| `gpu_smmu.compatible/#iommu-cells` | `"qcom,qsmmu-v500","qcom,adreno-smmu"`, `#iommu-cells=<2>` | `[R]` `IcelandGpuBoard.h:15` 注明 qsmmu-v500；`[X]` runtime.dts:26763,26765 | 同 SoC 文档/绑定 |

## 7. 从 `sm8550.dtsi` 中故意**未**采用的内容

- 未复制 SM8550 的 GIC 基址 `0x17100000/0x17180000`、UFS/GPU 中断或 `gpu@`/`gmu@`/`iommu@` 数值；本文件 GIC/UFS 数值独立来自 OPD2511 本机证据，GPU/GMU 来自 OPD2511/OPD2513 iceland 驱动源码与同 SoC 参考。
- 未导入 `kits/Sm8550Platform/` 或 `CONFIG_XNU_NATIVE_ADRENO` 之外的任何 SM8550 组件；`soc.toml` 只选择 `ArmCpu`、`ArmDTPlatform`，不含 `Adreno740/NativeMetal/QcomIris/NativeIOA2Audio`，避免与 iceland 的 Adreno840/音频/显示驱动冲突。
- `sm8550.config` 的 `CONFIG_XNU_NATIVE_ADRENO=y` 是唯一复用项（功能开关，非硬件地址）；本文件同样只在 `configs/sm8850.config` 保留该一行。

## 8. 12 GB 内存窗口适配核对

OPD2511 `evidence/device-dt.txt` `## memory nodes` 的 `reg` 共 20 段（每 4 个 32-bit 单元为 base/size）；用大端 DT 单元还原（`od -tx4` 展示为小端字，所以逐 word 字节反序）后，高段为：

| 原始 4-word 行（`device-dt.txt`） | 还原 base | 还原 size | 区间的含义 |
| --- | --- | --- | --- |
| `08000000 00000080 00000000 00e08f2f` | `0x0000000880000000` | `0x2f8fe000` | 高区低段（2.0–2.69 GiB 片段） |
| `08000000 000000b0 00000000 00001008` | `0x00000008b0000000` | `0x08100000` | 另一高区片段 |
| `09000000 00000080 01000000 00000080` | `0x0000000980000000` | `0x180000000` (6 GiB) | 到 0xb00000000 的 6 GiB 段 |
| `08000000 000000c0 00000000 000000c0` | `0x00000008c0000000` | `0xc0000000` (3 GiB) | 与上一行首尾相接，组成 `0x8c0000000..0xb00000000` 共 9 GiB 连续段 |

- `[L]` `evidence/device-dt.txt` 的 `## chosen`：`device_info.ddr_info=6|8|1|5|12`, `oplusboot.prjname=25926`, `serialno=<REDACTED_OPD2511_SERIAL>`；`[L]` `evidence/device-iomem-cmdline.txt:387`: `8c0000000-affdbefff : System RAM`；`## /proc/meminfo` `MemTotal: 11716172 kB`（12 GB SKU，约 11.17 GiB 可用/保留后）。
- 因此 `iceland.dts` 的 `memory@8c0000000` 原 `<0x08 0xc0000000 0x03 0x00000000>`（12 GiB，会越过 0xb00000000）改为 **`<0x08 0xc0000000 0x02 0x00000000>`**（8 GiB，覆盖 `0x08c0000000..0x0affffffff`）；窗口上界 `0xac0000000` 低于 OPD2511 clean System RAM 顶部 `0xaffdbefff`，保留约 `0x3fbefff`≈63.75 MiB 余量；窗口内 `iomem` 无 reserved（`iomem` 的 reserved 从 `0xae9e78000` 开始且处于 6 GiB 段之外）。
- `board.toml` 的 `[payload.adt] owned_memory_size = "0x180000000"`（6 GiB）**保持不变**；`owned_memory_excluded_ranges=64`、`owned_memory_outside_ranges=64` 不变。因 8 GiB 硬件窗口大于 6 GiB 自有窗口，不会越界。
- `iceland.dts` 的 `reserved-memory` 21 个 `no-map` 节点逐项未改动（原文件自带；本次未替换）。注：OPD2511 `device-dt.txt` 实际列出 67 个 `reserved-memory` 节点，其中 52 个有 `reg`、15 个无 `reg`（动态）；与指导书“21 个与 OPD2513 字节级一致”的描述需注意——21 是 iceland 参考 DTS 手写的 `no-map` 子集，不是运行时全部 reserved-memory 节点数。

## 9. 低段 DMA 窗口无冲突证明（`board.toml` `owned_memory_outside_reserved`）

待核区间（`UniXNU-iceland/board.toml`）：

| 名称 | 固定区间 | 长度 | 用途 |
| --- | --- | --- | --- |
| Audio DMA | `[0xac000000, 0xac100000)` | `0x00100000` (1 MiB) | `IcelandAudioProbe kLowDmaPa` |
| Wi-Fi DMA | `[0xb0000000, 0xb8000000)` | `0x08000000` (128 MiB) | `IcelandWifiRuntime kWifiDmaPa` |

核验步骤（全部离线，基于 OPD2511 证据）：

1. **在 `System RAM` 内**：`evidence/device-iomem-cmdline.txt:365` 的 `a6400000-c3dcffff : System RAM` 完整覆盖两个窗口：
   - `0xac000000 ≥ 0xa6400000` 且 `0xac100000 ≤ 0xc3dd0000`；
   - `0xb0000000 ≥ 0xa6400000` 且 `0xb8000000 ≤ 0xc3dd0000`。
   两者都不落入 `0xc4800000..0xd77fffff`、`0xe25a0000..` 等其他 System RAM 段之前的空洞，也不是 PCIe ECAM 区（`0x400000000+`）。
2. **`/proc/iomem` 中无子保留/内核占用**：`a6400000-c3dcffff` 行下唯一缩进子项是 `a7f00000-a7f07fff : reserved`（`:366`）；`iomem` 中 `[0xac000000,0xac100000)`、`[0xb0000000,0xb8000000)` 内没有任何 `reserved`/`Kernel code`/`Kernel data`/驱动映射行。
3. **与 OPD2511 `device-dt.txt` 的 reserved-memory 静态 `reg` 零重叠**：从 `evidence/device-dt.txt` `## reserved-memory nodes (name + reg)` 解析得 52 个带 `reg` 节点（含 2 个 0 size 的 `demura_region_*`），其余 15 个无 `reg`（`size + alloc-ranges` 动态分配，本身无固定区间可重叠）。对两个 DMA 区间逐一做半开区间相交测试：`base < dma_end && dma_base < base + size` → **0 个交集**。其中低段相近的静态保留区有 `device_info_mem@0xA7F00000` (`0xa7f00000,0x8000`)、`botloader_mem@0x81CE4000` 等，均在 DMA 窗口之外。解析明细脚本输出保存在 `handoff/logs/dma_reserved_overlap_check.txt`。
4. **结论**：两个 DMA 窗口 `[0xac000000,0xac100000)` 与 `[0xb0000000,0xb8000000)` 均落在 OPD2511 可用 `System RAM` 内，与 OPD2511 `reserved-memory` 全部 52 个静态 `reg`（以及 `/proc/iomem` 显示的 reserved/kernel 子区间）零重叠。它们可在 `owned_memory_outside_reserved` 中作为 DarwinBoot 不纳入 XNU VM 的固定外部 DMA 保留项继续使用。

## 10. DTS 编译结果

- 命令：`cpp -nostdinc -I ../UniXNU-sm8850-common/dts -x assembler-with-cpp dts/iceland.dts` → `dtc -I dts -O dtb -i ../UniXNU-sm8850-common/dts -o /tmp/iceland_test.dtb /tmp/iceland.preprocessed.dts`
- 结果：`CPP_EXIT=0`、`DTC_EXIT=0`，**0 error**；产物 5879 B，SHA-256 `172e85c6cd7085c71c802e11a2be944b00290cda0a2327fbbd0c2122a5afb5f2`；日志 `handoff/logs/dtc.log`。
- 仅有 1 条 warning：`sm8850.dtsi:116 ... Warning (unit_address_vs_reg): /soc@0: node has a unit name, but no reg or ranges property`。分析：`/soc@0` 已写 `compatible="simple-bus"`、`#address-cells/#size-cells=<2>` 与 `ranges;`（`dtc` 仍对无 `reg` 的带 unit-address 节点发该检查）；该命名是 `iceland.dts` 既有 `chosen/stdout-path = "/soc@0/serial@a9c000:..."` 所要求的路径，不改名以保持兼容；不是编译错误，也不影响 ADT 导出（ADT 导出按 `unixnu,adt-name` 的 GIC/UFS 节点计算 `/arm-io` 基址，`/soc@0` 本身不导出）。若终审要求零 warning，可在 `iceland.dts` 去掉 stdout-path 的 `/soc@0` 限定并重命名总线，但这会改变已审核的 `chosen` 约定，本阶段不擅改。

## 11. 仍需终审/补证的事项（blocker list）

1. **`evidence/dtree.tar` 必须重新生成**为真实归档（例如 `tar -chf dtree.tar -C / sys/firmware/devicetree/base` 之类），或提供可追溯的 OPD2511 完整 FDT 转储及哈希；本次严禁连接设备，不能替其补采。
2. `sm8850.dtsi` 中标注 `[X]` 的条目（`/timer` 四组 PPI、serial IRQ `0x343`、GPU `cx_host` IRQ `0x50`、配置/描述性 GPU `cx_dbgc`、`qdss_gfx`、GMU 第二窗口/GRQ 中断/兼容串、GPU-SMMU 26 个 IRQ 等）需用 OPD2511 完整 DT 再核；目前它们来自同一 SoC 的 OPD2513 运行树，数值可信但**未完成本机证据闭环**。
3. CPU `reg`/`unixnu,cluster-type` 与 `porting.toml` 记录来自 `UniXNU-iceland` 同 SoC 驱动/移植记录，非 OPD2511 本机 `/cpus` 原文；本机有 `MemTotal`/ddr_info 12 GB 与 CPU 数 `rcu_nocbs=0-7` 等旁证（8 核）但仍建议补采 `/cpus` 原文。
4. 以上未闭环前，即使 `kernel.macho`/`candidate boot.img` 编译产出，也只属于离线候选物，**禁止刷入设备**；需终审 AI 审核证据与产物后再由人工决定。
