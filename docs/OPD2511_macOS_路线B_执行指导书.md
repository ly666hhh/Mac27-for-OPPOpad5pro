# OPPO Pad 5 Pro (`OPD2511`) macOS 27.3 — 路线 B 执行指导书（交由执行 AI 离线完成，终审后再刷机）

> **编写日期**：2026-12-19  
> **目标**：在等待上游 `UniXNU-sm8850-common` 开源前，基于本机已采集的真实设备树与 `UniXNU-iceland`（一加平板 3 Pro `OPD2513`）源码，**纯离线**重建 `UniXNU-sm8850-common`、适配 `OPD2511`（12 GB + 256 GB）差异、完成 Linux/WSL2 下 XNU 12377 内核（`kernel.macho`）编译与自检。  
> **分工**：执行 AI 负责 Phase 1–5 的重活并输出可审计的交付物；**终审 AI（Antigravity）审核全部产物后，才由人工确认进行任何真机刷写**。

---

## 0. 最高优先级红线（违反任意一条立即终止）

1. **严禁接触平板（绝对禁止任何 `adb` / `fastboot` 命令）**：
   - Phase 1 备份与固件提取已全部完成，平板已无须连接电脑。**执行 AI 在整个过程中不得运行任何 `adb` 或 `fastboot` 命令**。
   - 禁止运行任何 `dd of=/dev/block/*`、`sgdisk`、`parted`、`wipefs`、`mkfs` 或触碰设备分区/GPT/槽位。
   - 禁止调用 `service call android.hardware.boot.IBootControl/default ...`。
   - 禁止修改或执行现有已验证文件：`tools/flash_boot_a_tries1.ps1`、`out/Mu-iceland-UNIXNU.img`、`OPD2511_UniXNU_UEFI_存档说明.md`。
2. **仅限纯离线 PC / WSL2 工作**：
   - 全部操作仅在 Windows 本机项目目录与 WSL2 `Ubuntu-24.04`（`~/opd2511/unixnu-ws/`）内完成，直接从 **Phase 2** 开始。
3. **严格零二进制入库规范**：
   - 任何闭源固件（`.fw`/`.bin`/`.mbn`/`.tlv`/`.img`）、IPSW/DMG/AEA、Mach-O/ELF 编译产物均只能放在 `inputs/`、`out/` 或 `.cache/`，**严禁 `git add` 或提交到任何 Git 仓库**。
4. **禁止编造硬件地址**：
   - `sm8850.dtsi` 中每一个寄存器基址、长度、中断号（IRQ/SPI/PPI）、CPU MPIDR、SMMU SID 必须来自本机证据文件 `evidence/dtree.tar` / `evidence/device-dt.txt` / `UniXNU-iceland` 实机驱动源码，并在 `handoff/sm8850_dts_audit.md` 中写明出处；严禁直接照抄 `sm8550.dtsi` 的数值而不核对。
5. **严禁在 PowerShell 与 WSL/ADB 间直接内联含 `$` 变量的双引号脚本**：
   - 传脚本给 `wsl` 或 `adb shell` 时，务必使用单引号 here-string（`@' ... '@`）并转换 `\r\n` 为 `\n`，或写入 `.sh` 文件再执行。

---

## 1. 已知硬件基线与现有本地资产（禁止重复探测）

### 1.1 设备实测基线（已验证，与 `OPD2513` 芯片 100% 一致）
- **机型**：OPPO Pad 5 Pro（`OPD2511` / `OP6546L1`），ColorOS 17 `OPD2511_17.0.2.300(CN01)`，内核 `6.12.69-android16-6-gb1d12d482d76-ab16966461-4k`。
- **状态**：BL 已解锁（`orange`，`flash_locked=0`），KernelSU LKM root；救砖后当前活动安卓槽位为 **`_a`**，空闲槽位为 **`_b`**，`/data` 剩余约 197 GiB。
- **SoC**：Qualcomm `SM8850P`（`CANOEP`，`soc_id=661=0x295`，Snapdragon 8 Elite Gen 5），8 核 Oryon V3（6×M + 2×P），4 KiB 页粒度，19.2 MHz 计时器，GICv3（`0x17000000` / `0x17080000`）。
- **外设（已实机核对与 `OPD2513` 一致）**：
  - 面板：`XN251_P_D_A0024_vid`（3392×2400 @ 120 Hz），`cont_splash_region @ 0xFC800000`（43 MiB），双 `KTZ8869` 背光（`14-0011`, `15-0011`）。
  - 触控：`novatek,nf_nt36536` SPI（`1a80000.spi`，`FW_NT36536_HUAXING.img`）。
  - GPU：Adreno 840（`gen80200_{aqe,gmu,sqe,zap}`，`kgsl-3d0@3d00000`，`kgsl-smmu@3da0000`）。
  - 音频：6× `TFA98xx`（`0-0034/36/37`, `22-0034/36/37`）+ `adsp.mdt`。
  - 无线/蓝牙：PCIe0 `WCN7860`（`17cb:0123`/`17cb:110e`）+ `brhbtfw20.tlv`。
  - 21 个 `reserved-memory` 区域与 `OPD2513` 字节级一致。

### 1.2 与 `OPD2513`（`UniXNU-iceland`）仅有的 3 处差异
1. **12 GB 内存（比 `OPD2513` 少 4 GB）**：
   - 实测高位干净 RAM：`0x8C0000000..0xAFFDBEFFF`（约 9.0 GiB，而 `OPD2513` 到 `0xBFFDBEFFF`）。
   - 对应修改：`dts/iceland.dts` 中 `memory@8c0000000` 的 `reg` 必须从 `<0x08 0xc0000000 0x03 0x00000000>` 改为 **`<0x08 0xc0000000 0x02 0x00000000>`**（8 GiB）；`board.toml` 中 `owned_memory_size = "0x180000000"`（6 GiB）保持不变。
2. **256 GB UFS 4.1（`sda`，4096 B/扇区）**：
   - 总扇区：`61,853,696` LBA（235.95 GiB）。
   - `sda11`（`rawdump`）：LBA `49,736..115,271`（256 MiB，与 `OPD2513` 完全一致，可直接沿用 `OPD2513LOG01` 日志区 LBA `49736..51783`）。
   - `sda15`（`userdata`）：LBA `4,444,908..61,853,690`（219.0 GiB）。**本阶段不分区，不构建 `userdata` 镜像**。
3. **活动槽位相反**：
   - 本机安卓在 `_a` 槽，未来测试/macOS 引导在空闲 `_b` 槽。

### 1.3 现有本地文件与工具路径
- **工作根目录**：`E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\`
- **实机设备树与内存证据**：
  - `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\dtree.tar`（完整 `/proc/device-tree` 打包，**核心数据源**）
  - `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\device-dt.txt`
  - `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\device-iomem-cmdline.txt`
  - `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\dt-memory-raw.txt`
  - `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\dt-reserved-raw.txt`
- **已验证 UEFI 产物与源码**：
  - 产物：`E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\out\Mu-iceland-UNIXNU.img`
  - WSL2 源码：`Ubuntu-24.04` 内的 `~/opd2511/uefi-iceland`（虚拟环境 `~/opd2511/venv/bin/python3`）
- **本地已有参考仓（可直接复制，省去重复克隆）**：
  - `UniXNU-iceland`：`C:\Users\hl\.gemini\antigravity\brain\308b0b2d-7048-4689-baf5-91edea4e0b79\scratch\iceland`
  - `UniXNU`：`C:\Users\hl\.gemini\antigravity\brain\308b0b2d-7048-4689-baf5-91edea4e0b79\scratch\unixnu_src\UniXNU`
  - `DarwinBoot`：`C:\Users\hl\.gemini\antigravity\brain\308b0b2d-7048-4689-baf5-91edea4e0b79\scratch\unixnu_src\DarwinBoot`
- **主机工具**：
  - `adb`：`D:\Oppo Connect\daemon\bin\adb.exe`
  - WSL2：`wsl -d Ubuntu-24.04`（注意：WSL 内直连 GitHub 较慢，需要新克隆 GitHub 仓库时，优先在 Windows 宿主机 `git clone` 到临时目录再拷贝进 WSL `~/opd2511/unixnu-ws/`）

---

## 2. 分阶段任务书（按顺序执行）

所有交付物、日志和总结统一汇总到：
`E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\handoff\`

---

### Phase 1（✅ 已完成 — 执行 AI 直接跳过，严禁再连 ADB）

> **完成状态（2026-12-19 已由 Antigravity 完成并校验）**：
> - **新 `_a` 槽备份**：已保存至 `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\slot_a_rescue_backup\`（`boot_a.img`、`init_boot_a.img`、`sde_gpt_pri_a.bin`、`sde_gpt_bak_a.bin`、`device_state_a.txt`、`sde_gpt_slots_a.txt`，主/备 GPT CRC32 全部 `OK=True`）。
> - **重要记录（供终审参考）**：救砖后 `sde` 上 `boot_a=0x7f`、`uefi_a/vbmeta_a/vendor_boot_a/recovery_a/init_boot_a=0x44`，而所有 `*_b` 分区当前均为 `0x00`（9008 单槽出厂状态，后续终审刷写 `_b` 前需先核查 `_b` 伴随分区是否已填充）。
> - **本机闭源固件（共 78 个文件）**：已完整提取至 `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\inputs\`（`gpu-fw/`、`touch-fw/`、`wifi-fw/`、`bt-fw/`、`adsp-fw/`），完整 SHA-256 清单见 `handoff/phase1_firmware_manifest.txt`。
> - **执行 AI 直接进入 Phase 2，把 `inputs/` 复制或软链到 WSL `~/opd2511/unixnu-ws/inputs/` 即可。**

---

### Phase 2：在 WSL2 建立 `UniXNU` 构建工作区与 Linux 工具链

1. **创建统一平级目录**（必须在 WSL ext4 分区 `~/opd2511/unixnu-ws/` 下，不要放在 `/mnt/e/` 以免编译极慢或软链/权限出错）：
   ```text
   ~/opd2511/unixnu-ws/
   ├── UniXNU/                # 复制本地 UniXNU 并视需要 git pull origin main（记录 HEAD commit）
   ├── UniXNU-iceland/        # 复制本地 scratch/iceland 作为 OPD2511 工作副本（不要改动原始 scratch）
   ├── UniXNU-sm8550-common/  # 克隆 https://github.com/UniXNU/UniXNU-sm8550-common（仅作只读模板）
   ├── UniXNU-sm8850-common/  # Phase 3 新建的 SM8850P Format 2 SoC 仓库
   ├── UniXNU-sheng/          # 克隆 https://github.com/UniXNU/UniXNU-sheng（共享高通源码）
   ├── NativeMetal/           # 克隆 https://github.com/UniXNU/NativeMetal
   ├── uefi-iceland -> ~/opd2511/uefi-iceland
   └── inputs/                # 链接或复制 Phase 1 固件（若有）
   ```
   - 提示：Windows 宿主机 `git clone` 比 WSL 快很多，可先在宿主机临时目录浅克隆 `UniXNU-sm8550-common`、`UniXNU-sheng`、`NativeMetal` 再复制到 `~/opd2511/unixnu-ws/`。
2. **安装 UniXNU Linux 主机编译工具链**：
   - 先阅读 `~/opd2511/unixnu-ws/UniXNU/docs/building.md` 的 `## Linux host` 章节与 `scripts/linux/setup-toolchain.py`。
   - 运行 `python3 scripts/linux/setup-toolchain.py --print-packages` 检查缺失包，并安装构建 XNU 所需的 Linux 工具链（`clang`、`lld`、`llvm`、`lzfse`、`device-tree-compiler`/`dtc`、`cmake`、`ninja`、`python3` 等）。
3. **Phase 2 验收**：记录各仓 `git rev-parse HEAD`、工具链路径与版本（`clang --version`、`dtc --version`、`lzfse -h` 等）到 `handoff/REPORT.md`。

---

### Phase 3（核心重活）：重建 `UniXNU-sm8850-common` 并适配 `OPD2511` 差异

#### 3.1 核对 `UniXNU-iceland` 对 `soc:` 的全部依赖接口
开始写代码前，先核实 `UniXNU-iceland/board.toml`、`feeds.toml`、`dts/iceland.dts` 及 `package/` 下全部源码对 `soc` 的引用。目前已确认 `board.toml` 通过 `soc:` 引用的 3 个入口是：
- `soc:configs/sm8850.config`
- `soc:patches/xnu-12377/series`
- `soc:dts/sm8850.dtsi`（被 `dts/iceland.dts` 第 2 行 `/include/ "sm8850.dtsi"` 包含）
- 以及 Format 2 SoC 仓库根目录必需的 `soc.toml`。

同时，在 `UniXNU-iceland/package/` 下全文 grep 所有 `compatible`、DT 节点路径（如 `fromPath`、`getProperty`、`IOServiceMatching`、`ufshc`、`kgsl`、`serial`、`pcie`、`qup`、`spmi`、`scmi` 等），确认除上述外是否还有内核驱动直接查找的 DT 节点。

#### 3.2 按最小精准原则构建 `~/opd2511/unixnu-ws/UniXNU-sm8850-common/`
参考 `UniXNU-sm8550-common`（极简结构，仅约 4 个核心文件，**不要把 `kits/Sm8550Platform/` 里的 SM8550 驱动盲目搬进来**，因为 `UniXNU-iceland` 已自带全部板级驱动）：

1. **`soc.toml`**（Format 2）：
   - `schema_version = 2`
   - `[soc]`：`name = "sm8850"`，`description = "Qualcomm SM8850P (CanoeP / Snapdragon 8 Elite Gen 5)"`。
   - `[components]`：`include = ["ArmCpu", "ArmDTPlatform"]`（**不要**加入 `Adreno740`、`QcomIris`、`NativeIOA2Audio`，避免与 `iceland` 的 Adreno 840 和音频驱动冲突）。
   - 检查 `UniXNU` 中解析 `soc.toml` 的 Python 代码（grep `soc.toml`），确保字段完全符合当前 `UniXNU` schema 校验。

2. **`configs/sm8850.config`**：
   - 检查 `UniXNU` 的 `arch:configs/common.config`、`os:configs/macos.config` 与 `UniXNU-iceland/configs/iceland_macos_defconfig`。
   - 保持极简（参考 `sm8550.config` 仅 `CONFIG_XNU_NATIVE_ADRENO=y`，避免与 `iceland_macos_defconfig` 冲突）。

3. **`dts/sm8850.dtsi`**（**最关键，必须基于 `evidence/dtree.tar` 实测提取**）：
   - 在 WSL 中把 `evidence/dtree.tar` 解包到临时目录（例如 `/tmp/opd2511_dt/`），使用 `dtc -I fs -O dts /tmp/opd2511_dt/...` 或 Python 脚本读取真实节点属性。
   - **必须核对并写入的节点**：
     - 根节点：`#address-cells = <2>;`、`#size-cells = <2>;`、`compatible = "qcom,sm8850p", "qcom,canoep", "qcom,canoe";`、`interrupt-parent = <&gic>;`。
     - `/cpus`：8 个 Oryon V3 核心（6×M + 2×P）的**实测 `reg`（MPIDR）**、`compatible`、`enable-method = "psci"`、`timebase-frequency = <19200000>`。
     - `/psci`：`compatible = "arm,psci-1.0";`、`method = "smc";`。
     - `/timer`：`compatible = "arm,armv8-timer";` 及从 `dtree.tar` 读取的精确 4 组 PPI `interrupts`。
     - `/soc@0`（`compatible = "simple-bus";`、`#address-cells = <2>;`、`#size-cells = <2>;`、`ranges;`）：
       - `gic: interrupt-controller@17000000`：`compatible = "arm,gic-v3";`、`unixnu,adt-name = "intc";`、`reg`（GICD + GICR 精确基址/大小）及 `redistributor-stride` 全部取自 `dtree.tar`。
       - `serial@a9c000`：匹配 `iceland.dts` 的 `chosen { stdout-path = "/soc@0/serial@a9c000:115200n8"; };`（核实 `dtree.tar` 中的 `reg` 和中断）。
       - `ufshc: ufshc@1d84000`：**标签名必须为 `ufshc`**（匹配 `iceland.dts` 末尾 `&ufshc`），`unixnu,adt-name = "ufshc";`，`reg` 与 IRQ 取自 `dtree.tar`（与 `porting.toml` 记录 `SPI 0x109` 交叉核验），默认 `status = "disabled";`。
       - `ufsphy_mem: phy@1d80000`：**标签名必须为 `ufsphy_mem`**（匹配 `iceland.dts` 末尾 `&ufsphy_mem`），`unixnu,adt-name = "ufsphy";`，`reg` 取自 `dtree.tar`，默认 `status = "disabled";`。
       - `gpu@3d00000` / `gmu@...` / `gpu_smmu: iommu@3da0000`：对照 `dtree.tar` 与 `UniXNU-iceland/package/adreno840/` 补齐精确 `reg`、`interrupts`、`iommus`。
       - 按 3.1 的 grep 结果，如 `UniXNU-iceland/package/` 还需要其他 SoC 节点，一律从 `dtree.tar` 精确提取后补入。
   - **强制 DTS 编译验证**：
     - 用 `cpp -nostdinc -I ../UniXNU-sm8850-common/dts -x assembler-with-cpp dts/iceland.dts | dtc -I dts -O dtb -o /tmp/iceland_test.dtb` 必须 **0 error**（记录任何 warning 并分析是否可忽略）。
     - 产出 **`handoff/sm8850_dts_audit.md`**：用表格列出 `sm8850.dtsi` 每一项硬件地址/中断/MPIDR 及其在 `dtree.tar` 中的原始路径与十六进制值。

4. **`patches/xnu-12377/series` 与 SoC 级补丁**：
   - 先阅读 `UniXNU-sm8550-common/patches/xnu-12377/` 里的 2 个补丁：
     - `sheng-platform-power.patch`
     - `native-smp-secondary.patch`
   - **逐项对比冲突与必要性**（结合 `UniXNU/patches/`、`UniXNU-iceland/patches/xnu-12377/` 的 9 个补丁以及 `UniXNU-iceland/package/power/IcelandPlatformPower.cpp`）：
     - 核查 `sheng-platform-power.patch` 修改了哪些 XNU 函数，是否与 `iceland-board-ufs-pac.patch` 或 `IcelandPlatformPower.cpp` 的 PSCI 关机/重启逻辑冲突。若无冲突且为 XNU 关机/重启钩子所必需，则保留或适配；若重复/冲突，说明原因并调整。
     - 核查 `native-smp-secondary.patch` 如何唤醒从核（MPIDR、PSCI `CPU_ON`、4K 页表初始化），检查是否硬编码了 SM8550 的核心布局/MPIDR 掩码，适配 SM8850P 8 核 Oryon V3 布局。
     - 检查 XNU `xnu-12377` 上游与 `iceland` 9 个补丁组合后是否存在缺符号、补丁上下文漂移或需要额外 SoC 级补丁的地方；所有改动写入 `UniXNU-sm8850-common/patches/xnu-12377/` 并在 `handoff/REPORT.md` 逐个补丁解释作用。

#### 3.3 `OPD2511`（12+256）最小差异适配（在 `UniXNU-iceland` 工作副本上修改）
1. 修改 `dts/iceland.dts`：
   - `memory@8c0000000`：`reg = <0x08 0xc0000000 0x02 0x00000000>;`（适配 12 GB RAM 顶部 `0xAFFDBEFFF`，留足余量）。
   - `model` 注释标注适配 `OPD2511`（不要随意修改 `compatible` 中 `oneplus,iceland` 避免驱动匹配失效）。
2. 核对 `board.toml` 中保留低段 DMA 区间：
   - 对照 `evidence/device-iomem-cmdline.txt` 与 `dt-reserved-raw.txt`，验证 `0xac000000:0x00100000`（音频 DMA）与 `0xb0000000:0x08000000`（Wi-Fi 128 MiB DMA）在 `OPD2511` 上均落在可用 `System RAM` 内且与 21 个 `reserved-memory` 零重叠，结果写入 `handoff/sm8850_dts_audit.md`。
3. 导出全部针对 `UniXNU-iceland` 的改动为 `handoff/opd2511_iceland.patch`。

---

### Phase 4：跑通 `unixnu` 校验、IPSW 按需拉取与 `kernel.macho` 编译

在 `~/opd2511/unixnu-ws/UniXNU` 中执行，每步保存完整日志到 `handoff/logs/`：

1. **配置、拉取上游源码与树装配**：
   ```bash
   ./unixnu defconfig iceland_macos_defconfig -D ../UniXNU-iceland
   ./unixnu fetch
   ./unixnu status --json | tee handoff/logs/status.json
   ./unixnu tree | tee handoff/logs/tree.log
   python3 scripts/porting-record.py check --device ../UniXNU-iceland
   ```
   - 核对 `status.json`：确认 `soc` 指向本地 `../UniXNU-sm8850-common`，`patch_series` 四层（`arch`/`soc`/`os`/`device`）全部解析无缺失。
2. **IPSW 信息与 KernelCache 按需提取**（不整包下载）：
   ```bash
   ./unixnu ipsw info | tee handoff/logs/ipsw_info.log
   ./unixnu ipsw fetch KernelCache | tee handoff/logs/ipsw_fetch.log
   ```
   - 若因网络代理或外部 URL 问题无法拉取，**记录精确报错并继续执行不依赖 IPSW 的 XNU 源码编译/补丁验证部分**，切勿卡死。
3. **编译内核**：
   ```bash
   python3 scripts/build-log.py --log handoff/logs/build_kernel.log -- ./unixnu build kernel
   ```
   - **防卡死降级策略（重要）**：
     - 如果完整 `iceland_macos_defconfig` 在某个外设驱动脚本（例如 `build-iceland-adreno840.py` 或 `build-iceland-legacy-display.py`）因缺少 macOS SDK、缺少本机闭源固件（Phase 1 跳过）或某 ABI 输入而失败：
       1. 先完整记录失败原因、缺少的具体文件/环境变量与最后 80 行报错；
       2. **不要魔改/破坏原 `iceland_macos_defconfig`**，而是新建一个最小首启配置 `configs/opd2511_bringup_defconfig`（仅保留核心 XNU + `ArmDTPlatform` + `ArmCpu` + `SoftwareAES` + `GopFramebuffer` + `IcelandUfs`/`rawdump` 日志，暂时关闭依赖外部固件/未就绪 SDK 的外设 archive），先编译产出**最小可真机验证的 Stage-3 `kernel.macho`**！
4. **严禁执行** `./unixnu build userdata`（本阶段不动磁盘也不生成百 GB 级分区镜像）。
5. **Phase 4 验收**：
   - 验证 `kernel.macho` 存在且为合法 `arm64e` Mach-O（记录 `file` / `llvm-objdump -h` 或 `python3` Mach-O header 检查结果、字节大小、SHA-256）。
   - 所有 XNU 补丁（`arch` + `soc` + `os` + `device`）应用 **0 reject**。

---

### Phase 5（仅在 Phase 4 产出 `kernel.macho` 后执行，纯离线打包与草稿脚本）

1. **离线打包测试用 payload 与候选 `boot.img`（绝不刷入）**：
   - 若 `kernel.macho` 与 `iceland.dtb` 均已产出，按 `UniXNU/docs/building.md` 执行 `./unixnu build payload`（若缺 `trust_cache` 或 `data_ramdisk`，使用最小早期诊断启动参数 `-v serial=3 debug=0x14e vc-text=1 opd2513-panic-reboot=1` 打包最小诊断 payload，并在 `REPORT.md` 标注缺失项）。
   - 将候选测试镜像输出到 `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\handoff\OPD2511-Stage3-Candidate.img`（**绝不覆盖 `out/Mu-iceland-UNIXNU.img`，绝不刷入设备**），记录 `boot.json` 与镜像大小/SHA-256。
2. **起草 `_b` 槽 `tries=1` 刷写脚本草稿（仅起草，严禁执行）**：
   - 参照已验证的 `tools/flash_boot_a_tries1.ps1`，生成 `handoff/flash_boot_b_tries1.ps1.draft`（刻意加 `.draft` 后缀防止误运行）。
   - 必须满足 5 条安全不变式（供终审 AI 逐行审查）：
     1. 硬断言当前活动槽位 `ro.boot.slot_suffix == "_a"` 且 `_a` 槽 `isSlotMarkedSuccessful(0) == 1`、`MergeStatus == 0`；
     2. 仅写入空闲槽 `/dev/block/by-name/boot_b`（绝不碰 `boot_a`/`init_boot_a`/`vbmeta*`/`uefi*`）；
     3. 切槽**必须先调用官方 AIDL** `service call android.hardware.boot.IBootControl/default 9 i32 1`；
     4. 仅在读取验证 `boot_b`（GPT entry #55）属性字节 `attr54 == 0x3f` 后，才将这**唯一 1 个字节**改为 `0x0f`（`tries=1`），绝不触碰任何其他分区条目；
     5. 同步更新主/备 GPT header 与 partition array CRC32，并在写回后回读校验主备 GPT CRC32 与 `attr54 == 0x0f`。

---

## 3. 终审交付物清单（供 Antigravity 审核）

执行 AI 完成后，请确保 `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\handoff\` 包含以下文件（所有纯文本/补丁/日志，严禁将闭源固件放进 Git）：

| 文件 | 内容与审核要点 |
| --- | --- |
| `handoff/REPORT.md` | 逐阶段状态（`PASS`/`PARTIAL`/`SKIPPED`/`BLOCKED`）、各仓库 commit、关键改动说明、遇坑与降级决策、未解决报错最后 50 行 |
| `handoff/sm8850-common/` | 完整 `UniXNU-sm8850-common` 源码副本（`soc.toml`、`configs/sm8850.config`、`dts/sm8850.dtsi`、`patches/xnu-12377/*`） |
| `handoff/sm8850_dts_audit.md` | `sm8850.dtsi` 每一项地址/IRQ/MPIDR 与 `evidence/dtree.tar` 实测值对照表 + 低段 DMA 区间无冲突证明 |
| `handoff/opd2511_iceland.patch` | 对 `UniXNU-iceland` 工作副本的完整 `git diff` |
| `handoff/phase1_firmware_manifest.txt` | Phase 1 固件与新 `_a` 槽备份清单（大小 + SHA-256；若跳过注明原因） |
| `handoff/logs/` | `status.json`、`tree.log`、`dtc.log`、`ipsw_info.log`、`ipsw_fetch.log`、`build_kernel.log` |
| `handoff/artifacts_sha256.txt` | `kernel.macho`（及候选 `boot.img` 如有）的 Mach-O 检查结果、大小与 SHA-256 |
| `handoff/flash_boot_b_tries1.ps1.draft` | `_b` 槽 `tries=1` 刷写脚本草稿（如到达 Phase 5；未执行） |

### 终审打回标准（执行 AI 自查）
- 执行过任何设备写入/重启命令 -> **直接打回**；
- `sm8850.dtsi` 存在未在 `evidence/dtree.tar` 中核对的寄存器或中断号 -> **直接打回**；
- `dtc` 编译 `iceland.dts` 报错或 XNU 补丁存在 reject -> **直接打回**；
- `REPORT.md` 声称成功但缺少对应 `handoff/logs/` 与 `artifacts_sha256.txt` 实证 -> **直接打回**。
