# OPPO Pad 5 Pro (`OPD2511`) macOS 27.3 Phase 7 离线系统镜像组装指导书

> **给执行 AI（DeepSeek）的硬红线**：
> 1. **严禁对平板执行任何写入命令**（禁止 `adb` 写分区、禁止 `sgdisk`/`parted` 改平板 GPT、禁止 `dd` 写 `sda`/`boot_a`）。本指导书全部在 **WSL2 离线完成镜像组装与校验**，最终由审核 AI（Antigravity）终审后，由用户确认再写平板。
> 2. **前提输入**：用户需先在 GitHub Actions 运行 `Phase 7 macOS 27.3 Runtime & Data Seed Builder` workflow，将下载解压后的 `opd2511-phase7-macos-runtime` 目录放入：
>    `E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\inputs\phase7-runtime\`
>    （包含 `data.dbr`、trustcache、`gpu-addon`、`SHA256SUMS.txt`）。

---

## 一、目标分区规划（256 GB UFS 4.1，`4096 B/扇区`）

- 整盘 `sda`：`61,853,696` 扇区（`last_usable = 61,853,690`）
- `sda15`（Android `userdata`）：`4,444,908 .. 36,687,871`（`32,242,964` 扇区 = **122.997 GiB**）
- **`sda16`（macOS `unixnu`）**：**`36,687,872 .. 61,853,690`**（`25,165,819` 扇区 = **96.000 GiB**，1 MiB 对齐）
  - 内含 Apple `26C5035r` IPSW 的 `OS` + `Cryptex1,SystemOS` + `Cryptex1,App` 只读 APFS 卷 + **64 GiB** `Data` 卷（UUID `0D5A03BA-A045-4978-B6C0-F38FEBD8EC96`，与已验证通过的 Phase 6 完整外设内核 `OPD2511-Phase6-full-kernel.macho` 完全匹配，无需重编内核！）。

---

## 二、执行步骤（全部在 WSL2 `~/opd2511/unixnu-ws/UniXNU`）

1. **校验 GitHub Actions 产物完整性**：
   - 核对 `inputs/phase7-runtime/SHA256SUMS.txt`，确认 `data.dbr` 内 APFS 卷 UUID 精确等于 `0D5A03BA-A045-4978-B6C0-F38FEBD8EC96`。
   - 检查 `trustcache` 与 `gpu-addon` 非空且格式合法。
2. **更新 `UniXNU-iceland/board.toml` 的 96 GiB `sda16` 布局**：
   - `[userdata]`：`first_lba = 36687872`、`last_lba = 61853690`、`lba_bytes = 4096`。
   - `[payload.runtime]`：`data_gib = 64`。
3. **离线生成 `sda16` 写入镜像与校验清单（`./unixnu userdata`）**：
   - 使用 `./unixnu userdata -D ../UniXNU-iceland --dry-run` 先核对 `OS`/`SystemOS`/`App` + `data.dbr` + 对象总大小完全落在 96 GiB（`25,165,819` 扇区）内且无重叠。
   - 生成稀疏可写镜像 `out/OPD2511-Phase7-sda16.img`（或分段写入脚本 + 各段精确 offset/length/SHA-256 清单，便于通过 `adb` 流式写入 `sda16` 而无需在手机 `/data` 中转 30 GB 文件）。
4. **组装最终版 `OPD2511-Phase7-boot.img`（`boot_a`）**：
   - 基于已真机零 Panic 验证通过的 `OPD2511-Phase6-full-kernel.macho`（`b4b4db80...`）、完整外设 `kernel.macho.adt`（含 `AAPL,phandle=1`、以及 `memory-map` 中对应的 `TrustCache`/`GpuAddon`/`RootPolicies`/`PackedRAMDisk` 条目）。
   - 用干净 `mformat -F` FAT32 + `ramdisk.encode` 打包 `UNXNFAT1`，检查总大小 `<= 64 MiB`（`Payload_RAM` 上限；若 `data.dbr` 已写入 `sda16` 且 `persistent_data=true`，确认启动后直接从 `sda16` 挂载，避免 `boot_a` 超限）。
   - 拼接 `BootShim_Phase7.bin`（**两处**拷贝与 D-cache clean 长度均更新为精确 `UNXNFAT1` 16 字节对齐长度）+ `DEBUG_CLANGPDB` `SILICIUM_UEFI.fd`（含 64 MiB `PAYRAM` 修复）+ `UNXNFAT1` → gzip + `opd2511_live.fdt` → `out/OPD2511-Phase7-boot.img`（`< 60 MiB`）。
5. **输出终审报告 `handoff/phase7/PHASE7_REPORT.md`**：
   - 列出 `sda16` 分段布局表（LBA 偏移、字节数、SHA-256）、`OPD2511-Phase7-boot.img` 拆包自检结果与最终 `adb` 写入命令草案，停止等待 Antigravity 终审。
