# OPPO Pad 5 Pro（OPD2511 / 12+256）UniXNU UEFI 真机跑通存档

更新日期：2026-12-17

## 1. 当前实机验证状态

- **已跑通里程碑**：`BootShim` → Mu-Silicium SEC/PrePi（`KaanapaliPkg`）→ 12 GB 高端内存 `DXE_Heap`（`0x8C0000000`）→ `SimpleFbDxe`（3392×2400 GOP）→ `BdsDxe` → **`UniXNU 0.1.0` 图形启动菜单 + `DarwinBoot` + `UniXNURamDiskDxe`**。
- **自动回退闭环**：菜单倒计时结束执行 `Return to firmware`（PSCI 软重启，不进 900E），配合闲置槽 `tries=1`，自动无感切回主力安卓槽。
- **已验证产物**：
  - `out/Mu-iceland-UNIXNU.img`（2,752,512 B，SHA-256 `7644a8acdf2b2672132c3672fa70dead9e7e0ea369bf2129980be782d9ed70e3`）
  - 对应 `SILICIUM_UEFI.fd` 空间：`FVMAIN_COMPACT` 仅占 29%（余量 2.22 MiB）。

## 2. 本机 12+256 硬件与系统基线（2026-12-17 救砖恢复后实测）

- **机型 / 主板**：`OPD2511` / `OP6546L1` / `SM8850P` / DT `Canoe MTP,iceland`（与一加平板 3 Pro `OPD2513` 芯片级 100% 同源：双 `KTZ8869`、6× `TFA98xx`、`NT36536`、`XN251_P_D_A0024_vid`、`WCN7860`、Adreno 840、双 `SC8547D`、`WCD939x`）。
- **安卓系统与槽位（重要变更）**：
  - 系统：`OPD2511_17.0.2.300(CN01)`，内核 `6.12.69-android16-6-gb1d12d482d76-ab16966461-4k`
  - BL 与 Root：BL **保持解锁**（`verifiedbootstate=orange`、`flash_locked=0`）；KernelSU 3.2.5 LKM 已刷入 `init_boot_a`
  - **现役主力安卓槽已变更为 `_a` 槽**（**绝不覆盖 `boot_a` / `init_boot_a` / `vbmeta*` / `uefi_*`**）；闲置测试槽为 **`_b` 槽**
  - 存储余量：`/data` 总计 219 GiB，剩余约 **197 GiB**（双系统空间极其宽裕）
- **12 GB 高端干净 RAM**：`0x8C0000000..0xAFFDBEFFF`（~9.0 GiB）。适配 `UniXNU-iceland` 时把 `dts/iceland.dts` 的 `memory@8c0000000` 长度从 `0x3_00000000`（12 GiB）改为 **`0x2_00000000`（8 GiB）**，`owned_memory_size` 保持 `0x180000000`（6 GiB）即可。
- **256 GB UFS 分区（4 KiB 扇区）**：
  - `sda` 总计 `61,853,696` LBA（235.95 GiB）
  - `sda11`（`rawdump`）：LBA `49,736..115,271`（256 MiB，与 `OPD2513` 一致）
  - `sda15`（`userdata`）：LBA `4,444,908..61,853,690`（219.0 GiB），后续可切 80–100 GiB 给 `sda16`（`unixnu`）。

## 2.5 血泪红线（严禁再踩）

1. **严禁绕过官方 `IBootControl` 手动改 `sde` GPT 槽位**：切槽必须先调用 `service call android.hardware.boot.IBootControl/default 9 i32 <slot>` 让全部 40+ 个 `_a`/`_b` 分区同步切换，之后只允许修改目标 `boot_*` 的 `tries` 位（`0x3f → 0x0f`）。
2. **高通 GPT 属性字节（entry +54）位域**：`bit 0..1 = priority`、`bit 2 = active`、`bit 3..5 = tries`、`bit 6 = successful`、`bit 7 = unbootable`（**不是** AOSP 通用 `slot_metadata` 位域）。
3. **现役槽位校验**：当前主力安卓在 **`_a` 槽**，`tools/flash_boot_a_tries1.ps1` 是旧 `_b` 主力槽时期的脚本（自带门禁会拒绝在 `_a` 槽运行）；后续若要测闲置槽，必须针对 **`boot_b`（entry #55，`setActiveBootSlot(1)`）** 适配并在操作前重新备份最新的 `sde` GPT。

## 3. WSL 中改通的关键修改（`~/opd2511/uefi-iceland`）

1. **优化 `FrameBufferSerialPortLib.c`**（原文件已备份 `.bak`）：将每次 `SerialPortWrite` 全刷 43 MiB 缓存改为只刷当前 2 行文字带（~1 MiB），并在 `iceland.dsc` 设 `PcdFrameBufferDelay|0`，彻底消除 `DEBUG` 刷屏触发 Gunyah 看门狗进 900E。
2. **改用纯净开源 DXE 集合**（原厂商 `DXE.inc` / `APRIORI.inc` 已备份 `.vendor.bak`）：保持 `USE_CUSTOM_DISPLAY_DRIVER = 0`（`SimpleFbDxe` 3392×2400 GOP），移除会关断 Video-Mode LCD 时钟导致纯白屏的厂商 `ClockDxe`/`PmicDxe` 等，并注释 `iceland.fdf` 中依赖厂商协议的 `RamManagerDxe`（原文件已备份 `.bak`）。
3. **接入 `UniXNUPkg` + `DarwinBootPkg`**：已复制至仓库根目录并在 `iceland.dsc` / `iceland.fdf` 接入 `UniXNU`、`UniXNUDxe`、`UniXNURamDiskDxe`、`DarwinBoot`、`DiskIoDxe`、`PartitionDxe`。

### 复现编译命令（WSL Ubuntu-24.04，约 11 秒）

```bash
cd ~/opd2511/uefi-iceland
~/opd2511/venv/bin/python3 build_uefi.py -d iceland -r DEBUG
```

### 单次测试脚本说明

- 旧脚本 `tools/flash_boot_a_tries1.ps1` 绑定的是“主力在 `_b`、测 `boot_a`”布局（自带门禁，在当前 `_a` 槽下会自动拒绝执行，防误刷）。
- 当前主力槽在 `_a`，后续若需测试闲置槽，应改写为刷 **`boot_b`（`setActiveBootSlot(1)` + entry #55 `0x3f→0x0f`）**。

## 4. 关键备份位置

- `evidence/`：旧 `_b` 槽时期的分区与 GPT 备份（**注**：2026-12-17 重刷后槽位已切至 `_a`，后续动分区前请先对当前 `_a` 槽重新备份一份 `boot_a` / `init_boot_a` / `sde` GPT）。
- `C:\Users\hl\.gemini\antigravity\brain\308b0b2d-7048-4689-baf5-91edea4e0b79\scratch\ota_backup\`：同版本 `17.0.2.300` 的原厂 `init_boot_b_pre_ksu.img` 与 KernelSU 3.2.5 修补版 `init_boot_b_patched.img`（已用于恢复 `init_boot_a` Root）。

## 5. 等 `UniXNU-sm8850-common` 公开后的恢复步骤

1. 盯住 `github.com/zhangxucheng018` 发布 `UniXNU-sm8850-common`（若同时公开 `uefi-iceland` 可参考其中的 `Opd2513UfsLogDxe` / `AdvancedLogDxe` 日志回采）。
2. 从本机提取 `UniXNU-iceland/proprietary-files.txt` 所列固件（GPU/触控/Wi-Fi/BT/ADSP），保持闭源固件不入 Git。
3. 改 `UniXNU-iceland` 的 12+256 参数（`dts` 高端 RAM `8 GiB`、切好 `sda16` 后的 LBA、新生成 `data.dbr` 的 UUID），编译 XNU 12377 + Prelink + 解密 macOS 27.3 `26C5035r` IPSW。
4. 备份平板安卓数据 → 切出 `sda16`（80–100 GiB）→ 写入 macOS 系统卷并刷入**闲置的 `boot_b` 槽**（保持主力 `_a` 槽安卓不动）启动进桌面。
