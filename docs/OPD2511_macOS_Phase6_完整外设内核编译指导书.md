# OPPO Pad 5 Pro (`OPD2511`) macOS 27.3 Phase 6 执行指导书（完整外设内核 `iceland_macos_defconfig` 编译）

> **给执行 AI（DeepSeek）的硬红线**：
> 1. **严禁执行任何真机写入命令**（禁止 `adb push` 写入分区、`dd` 写块设备、`fastboot flash`、改写 GPT 或重启平板）。本阶段为 **100% 离线 WSL2 编译与验证**，所有产物交由审核 AI（Antigravity）终审后再由用户确认刷机。
> 2. **严禁回退或覆盖已验证通过的 Stage-3 修复**：以下 4 处修复已在 OPPO Pad 5 Pro 真机上实现 **零 Panic 跑通至 APFS `Waiting on IOMedia`**，必须完整保留：
>    - `~/opd2511/unixnu-ws/UniXNU/scripts/unixnu/kernel.py`（`arm64e` 启用 `-fptrauth-function-pointer-type-discrimination` 与 `IIG=iig-pac-wrap.sh`）
>    - `~/opd2511/unixnu-ws/UniXNU/scripts/unixnu/devicetree.py`（同步输出 `AAPL,phandle`）
>    - `~/opd2511/unixnu-ws/UniXNU/scripts/unixnu/patches.py`（离线复用已恢复的 Apple 头文件，零网络依赖）
>    - `~/opd2511/unixnu-ws/UniXNU-iceland/patches/xnu-12377/{iceland-board-ufs-pac.patch,iceland-arm64e-ptmf-workloop.patch}`（256 GB `OPD_RAWDUMP_LAST_LBA` 与 `OSMetaClass.h` `_ptmf2ptf` PAC 重签）
> 3. **严禁破坏 `opd2511_bringup` 已有产物**（`out/iceland/macos-27.3-26C5035r/opd2511_bringup/` 与 `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\out\OPD2511-Stage3-V12.img` 为已知良好基线，只读不删）。
> 4. **禁止将二进制、固件或设备序列号写入 GitHub 仓库**；所有可审核日志与最终产物统一输出到 `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\handoff\phase6\` 与 `out\`。

---

## 一、背景与当前起点

- **WSL2 环境**：`Ubuntu-24.04`（20 核），工作区 `~/opd2511/unixnu-ws/`（`UniXNU`、`UniXNU-iceland`、`UniXNU-sm8850-common`），工具链 `/opt/unixnu-linux`（clang-24 + ld64-956.6 + migcom/iig/lzfse）。
- **真机已验证基线**：`opd2511_bringup_defconfig`（V12）已在 12+256 `OPD2511` 上零 Panic 跑通至 BSD + APFS `Waiting on IOMedia`，确认 8 核 Oryon V3、EL1 5-key PAC、8.22 GiB RAM、UFS 4.1 `rawdump` 日志回采全正常。
- **本阶段唯一目标**：在完全保留上述 `arm64e` PAC 修复的前提下，打通完整外设配置 **`iceland_macos_defconfig`**（开启 LegacyDisplay、NT36536 触控、Adreno 840 GPU、WCN7860 Wi-Fi/BT、音频、完整 owner 挂载链），产出：
  1. 完整外设版预链接且已 POST 密封的 **`OPD2511-Phase6-full-kernel.macho`**（+ `.crypto-hmac.json` + 含 `AAPL,phandle` 的 `.adt`）
  2. 可直接用于无损 `tries=1` 真机测试的 **`OPD2511-Phase6-V1.img`**（沿用 V12 已验证的 `BootShim` + `DEBUG_CLANGPDB` UEFI FD + `UNXNFAT1` 打包流程）
  3. 完整自检与审核报告 **`handoff/phase6/PHASE6_REPORT.md`**

---

## 二、需要解决的 4 项明确任务

### 任务 1：解决 `archive-11-build-iceland-legacy-display` 编译失败

- **上次停点日志**：`~/opd2511/unixnu-ws/UniXNU/out/iceland/macos-27.3-26C5035r/iceland_macos/logs/archive-11-build-iceland-legacy-display.log`
- **已知现象**：
  1. 此前在编译 `ShengHidInput/NativeHidInput.cpp` 时缺少 `IOKit/graphics/IOGraphicsTypes.h`（以及可能连带缺少的少量开源 IOKitGraphics 公开头文件），并导致 clang-24 报错后触发前端崩溃（signal -6）。
  2. 注意上次 `iceland_macos` 编译时使用的是修复前的旧 `kernel.py`（当时 `--target=arm64-apple-ios27.0` 且无 `-fptrauth-function-pointer-type-discrimination`）。
- **要求做法**：
  1. 先清理 `out/iceland/macos-27.3-26C5035r/iceland_macos/tree/build`（确保**所有** `iceland_macos` 目标文件与 archive 均用已修复的 `arm64e` PAC 标志重新编译，绝不混入旧的无 type-discrimination `.o` 文件！）。
  2. 阅读 `archive-11-build-iceland-legacy-display.log` 开头所有真实报错，确认缺失的头文件清单。
  3. 从 Apple 开源仓（`IOGraphics` / `IOHIDFamily`）或现有 `UniXNU` 源码树中补齐最小必要公开头文件到 fakeroot / include 路径（仅补开源公开类型定义，**禁止**魔改或删减驱动功能）。
  4. 若 `clang-24` 在 `NativeHidInput.cpp` 仍触发前端 assertion（signal -6），必须定位触发该 assertion 的具体代码行/编译选项，做最小无副作用兼容修复（记录原因与 diff，不得跳过 `NativeHidInput.o`）。

### 任务 2：打通 `archive-12-build-iceland-adreno840` 与完整外设链接

- 检查 `UniXNU-iceland/package/build-iceland-adreno840.py` 的全部输入依赖（注意：本机 78 个真机固件位于 `/mnt/e/hl/MyDocuments/deepseek-harness/default-workspace/opd2511-port/inputs/`，其中 `gpu-fw` / `touch-fw` / `wifi-fw` / `bt-fw` / `adsp-fw` 均已就绪）。
- 确保 `iceland_macos_defconfig` 完整编译通过 **archive-01 到 archive-12 + 全部 component + XNU 链接（0 `libBringupStubs.a` 链接桩！）+ `emit_prelink.py` 预链接**。
- 严禁在完整外设内核中使用 `libBringupStubs.a` 冒充真实驱动。

### 任务 3：256 GB `sda16` (`unixnu`) 动态 GPT 适配（为 Phase 7 做准备）

- **现状**：`OPD2511` 256 GB UFS 的 `sda` 总计 `61,853,696` 个 4K 扇区（`last_usable = 61,853,690`），`rawdump` (`sda11`) 在 LBA `49,736..115,271`，`userdata` (`sda15`) 当前在 LBA `4,444,908..61,853,690`（219.0 GiB）。
- `iceland-board-ufs-pac.patch` 中当前仍硬编码了 512 GB `OPD2513` 的 `OPD_UNIXNU_FIRST_LBA = 45801216` / `OPD_UNIXNU_LAST_LBA = 124444415`。
- **要求改造**（最小外科手术式修改 `iceland-board-ufs-pac.patch`）：
  1. 在 `opd_verify_gpt_locked()` 中，解析 GPT Entry #16（index 15）：只要分区名为 UTF-16 `"unixnu"` 且满足 `ux_first >= 4444908`、`ux_last < blocks`、`ux_last > ux_first + 262144`（至少 1 GiB），即**动态采纳** `opd_unixnu_first_lba = ux_first`、`opd_unixnu_last_lba = ux_last`，并设 `opd_unixnu_verified = true`！
  2. 同步将写边界保护（`opd_ufs_write10_bounded`）与 `opd_ufs_unixnu_init` 中的范围检查改为使用动态的 `opd_unixnu_first_lba` / `opd_unixnu_last_lba`（保持只允许写入 `rawdump` 前 8 MiB 与 `unixnu` 分区内部的安全边界，绝不放宽越界保护！）。
  3. 同步检查 `IcelandUfs` / `IcelandSourceStorage` 是否还有其他硬编码 `45801216` / `124444415` 的位置并统一动态化。

### 任务 4：验证与打包 `OPD2511-Phase6-V1.img`

编译完完整外设内核 `kernel.macho` 后，必须执行全部 5 项自动化验收并写入报告：

1. **PAC 符号与指令验证**：
   - 反汇编 `com.apple.kernel` 内的 `_source_corecrypto14_bootstrap`，确认包含 `mov x17, #58622`（`0xe4fe`）+ `blraa`（严禁出现 `blraaz`）。
   - 检查 `IOService.iig.cpp` 包含 `ptrauth_auth_and_resign`，确认 `IOService::_Dispatch` 内无 `pacia` 与紧随 `blraa` discriminator 不一致的指令对。
2. **驱动符号存在性验证**：
   - 确认 `kernel.macho` 符号表中包含真实外设驱动符号（Adreno 840、LegacyDisplay/Backlight、Touch/NT36536、Wi-Fi/WCN7860、BT、Audio、IcelandUfs），且 **不包含** `opd2511_bringup_stubs` 桩符号。
3. **ADT 验证**：
   - 使用已修复的 `devicetree.py` 生成完整外设版 `kernel.macho.adt`，dump 并验证 `intc` 存在 `AAPL,phandle=1`，以及 GPU/Display/Touch/Wi-Fi/BT/UFS 节点全部齐全且 12 GB 内存上限正确。
4. **POST 密封**：
   - 使用 `iceland` 完整 `kernel_args`（含 `use_contiguous_hint=0 interrupt-masked-debug-mode=0 sched_preemption_disable_debug_mode=0 opd2513-panic-reboot=1`）运行 `UNIXNU_XNU_ARCH=arm64e python3 scripts/seal-source-crypto-kernel.py` 生成密封内核与 `.crypto-hmac.json`。
5. **打包真机测试镜像 `OPD2511-Phase6-V1.img`**：
   - 使用干净新建的 `mformat -F` 200 MiB FAT32 镜像（禁止在旧 FAT 上 `mdel` 导致残留膨胀）+ `ramdisk.encode` 压成 `UNXNFAT1`（应约 38–42 MiB，16 字节对齐）。
   - 按 `UNXNFAT1` 实际字节长度生成 `BootShim_Phase6.bin`，与已验证的 `~/opd2511/uefi-iceland/Build/icelandPkg/DEBUG_CLANGPDB/FV/SILICIUM_UEFI.fd`（3 MiB）拼接 gzip 后追加 `opd2511_live.fdt`，打包成 Android boot v4 格式的 `out/OPD2511-Phase6-V1.img`（须 < 60 MiB，确保 64 MiB `Payload_RAM` 与 95.9 MiB AVB 尾安全余量充足）。

---

## 三、交付物清单（供 Antigravity 终审）

请将以下全部文件输出到指定路径，完成后停止等待审核：

1. `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\out\OPD2511-Phase6-full-kernel.macho`（+ `.crypto-hmac.json` + `.adt`）
2. `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\out\OPD2511-Phase6-V1.img`（记录精确字节数与 SHA-256）
3. `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\handoff\phase6\PHASE6_REPORT.md`：
   - 本次修改的所有文件清单与完整 `git diff` 摘要
   - archive-11 / archive-12 修复说明
   - 256 GB `sda16` 动态 GPT 改造说明与越界保护核对
   - 5 项自动化验收的真实命令输出（PAC 反汇编、驱动符号、`AAPL,phandle`、POST 密封、镜像大小与 SHA-256）
4. `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\handoff\phase6\patches\`：本次新增/修改的全部纯文本 `.patch` 文件。
