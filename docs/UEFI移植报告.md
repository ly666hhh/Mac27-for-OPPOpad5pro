# OPD2511（OPPO Pad 5 Pro）UEFI 移植报告

生成时间：2026-12-16 02:48 +08:00
目标设备：OPPO Pad 5 Pro / `OPD2511` / `OP6546L1` / SM8850P（`canoe`）/ 12 GB
基线：Project Silicium `uefi-iceland`（commit `c8ba924`，"pma120-uefi-build base + icelandPkg scaffold"）

---

## 1. 结论

**可编译、可产出可刷写的 UEFI 引导镜像，但尚未在真机验证。**

| 项目 | 状态 |
| --- | --- |
| `SILICIUM_UEFI.fd` 构建 | ✅ 成功，`PROGRESS - Success`，Return Code `0x00000000` |
| `Mu-iceland.img` 打包 | ✅ 成功，3,289,088 B |
| 4 个 MuPatches 生效 | ✅ 逐条反汇编核验通过 |
| SMBIOS 机型标识 | ✅ 已修正为 Pad 5 Pro / OPD2511 |
| 真机启动 | ❌ **未验证**（用户要求只读，全程未写设备） |

产物：

| 文件 | 大小 | SHA-256 |
| --- | --- | --- |
| `SILICIUM_UEFI.fd` | 3,145,728 B | `58e0189941a8e23e14df0df6f2b9ed728eecd9820f9c70734a903199085d557e` |
| `Mu-iceland.img` | 3,289,088 B | `f5241bec456337e74cfe53ed9b45dace83bfcbff42fac08d88dd93f6962031eb` |

位置（WSL）：`~/opd2511/uefi-iceland/`，FD 在 `Build/icelandPkg/RELEASE_CLANGPDB/FV/`。

---

## 2. 移植做了什么

上游 Silicium 仓库**已经自带 `icelandPkg` 脚手架**（由基线 commit 引入），因此本次移植不是从零建包，而是**把脚手架修成能编译、且与本机硬件匹配**。

### 2.1 补齐构建依赖（4 项，原仓库缺失）

| 缺失项 | 问题 | 处理 |
| --- | --- | --- |
| `Binaries/iceland/` | 完全不存在，59 个 INF 全部无法解析 | 从 `uefi_b.img`（`/dev/block/sde45` 只读 dump，5,242,880 B）解出 2 个压缩 FV，提取 59 个 vendor DXE 的 `.efi`/`.depex`（52 个）+ 97 个 RawFiles + 59 个 INF 包装，共 6.3 MB。**59/59 已逐字节取证**，见 `BINARIES来源取证报告.md` |
| `Resources/DTBs/iceland.dtb` | 目录不存在 | 从 `Platforms/OnePlus/icelandPkg/FdtBlob/oneplus-iceland.dtb` 复制（1,848,213 B） |
| `Resources/MuPatches/` | 目录不存在，构建脚本硬编码引用 5 个补丁 | 建立 4 个实际补丁（见 2.3） |
| `Resources/Configs/iceland.toml` | 带 UTF-8 BOM，`tomllib` 直接崩 | 剥离 BOM（并清理 `Resources/Configs/*.toml` 全部 BOM） |

`Binaries/iceland` 的 INF 结构示例（`QcomPkg/Drivers/ChipInfoDxe/ChipInfoDxe.inf`）：

```ini
[Defines]
  BASE_NAME  = ChipInfoDxe
  FILE_GUID  = 10E193DF-9966-44E7-B17C-59DD831E20FC
  MODULE_TYPE = DXE_DRIVER
  ENTRY_POINT = EfiEntry
[Binaries.AARCH64]
  DXE_DEPEX|ChipInfoDxe.depex|*
  PE32|ChipInfoDxe.efi|*
```

即：**厂商 DXE 二进制 + 最小 INF 包装**，不需要源码即可链接进 FV。

### 2.2 修 `build_uefi.py`（3 处，均有备份 `build_uefi.py.bak`）

1. **`handle_git_patch` 从 `git apply` 改为 GNU `patch`**
   原因：`Mu_Basecore` 在父仓库中是 **untracked** 目录，`git apply` 对其**静默 no-op**——返回码 0，但一个 hunk 都没打。这是最危险的坑：构建"成功"了，补丁却完全没生效。GNU `patch` 不关心 git 跟踪状态。
   同时捕获 stdout+stderr，出现 `Skipped patch` / `previously applied` 即判失败。

2. **加 `--dry-run` 幂等预检**
   `patch -R` 对已还原的补丁返回 rc=1 且 `Unreversed patch detected!`，会让整轮构建 abort。改为先 dry-run，失败即认为"已是目标状态"，返回 True。

3. **`compile_uefi` 包进 `try/finally`**
   无论构建成败都反向还原 4 个补丁，避免 `Mu_Basecore` 长期带补丁污染下次构建。

4. 移除对不存在的 `AsmMacroLib.patch` 的引用（原代码引用 5 个补丁，实际只有 4 个）。

### 2.3 4 个 MuPatches 及其核验

| 补丁 | 作用 | 核验方式 | 结果 |
| --- | --- | --- | --- |
| `Usb-Bus` | `USB_BUS_TPL` 由 `TPL_NOTIFY` 改为 `TPL_CALLBACK`，修复 USB 枚举死锁 | 反汇编 `UsbBusDxe.efi`，统计 `mov w0, #0x8`(TPL_CALLBACK)=16 处、`mov w0, #0x10`(TPL_NOTIFY)=0 处 | ✅ |
| `Boot-Manager` | 隐藏 "UEFI Misc Device"、新增 Power Off / Exit 菜单项、配色改为黑底白字 | `BootManagerMenuApp.efi` 中 UTF-16LE 字符串 `UEFI Misc Device` / `Power Off` / `Exit` 各 1 次 | ✅ |
| `Timer` | 覆盖 ARM 通用定时器频率 PCD | `AutoGen.c:138-140` 出现 `_PCD_TOKEN_PcdTimerFreqOverwrite` / `_PCD_SIZE_... 8` | ✅ |
| `Auth-Service` | `EfiAtRuntime()` 时拒绝写认证变量，避免退出 BootServices 后崩 | 代码进入 `AuthService.c`，`UefiRuntimeLib` 已链接 | ✅ |

> ⚠️ 核验陷阱：直接在 `SILICIUM_UEFI.fd` 里搜这些字符串是 **0 次**——`FVMAIN` 被压缩在 `FVMAIN_COMPACT` 内。必须查解压后的 `Build/.../AARCH64/**/*.efi` 或 `FV/FVMAIN.Fv`。

### 2.4 设备适配修正

**SMBIOS 标识错误**（脚手架从同族平台抄来）：

| 字段 | 原值（错） | 改为 | 依据 |
| --- | --- | --- | --- |
| `PcdSmbiosSystemModel` | `Pad 3 Pro` | `Pad 5 Pro` | `ro.vendor.oplus.market.name` |
| `PcdSmbiosSystemRetailSku` | `OPD2513` | `OPD2511` | `ro.product.model` |
| `PcdSmbiosSystemBoardModel` | `OPD2513` | `OPD2511` | 同上 |

`SM8850P`、`OnePlus`、分辨率 `3392×2400` 经核验本就正确（`ro.soc.model=SM8850P`、`wm size=2400x3392`）。

**内存映射已按 12 GB 机型改写**（`MemoryMapLib.c`，脚手架已含）：

```c
{"DXE_Heap", 0x8C0000000, 0x10000000, ...}   // 原 16GB 机型为 0xB00F0000
```

真机 `/proc/iomem` 显示 `8c0000000-affdbefff : System RAM`，与上述基址吻合；`MemTotal=11,716,172 kB`（11.17 GiB）确认是 12 GB 机型。

---

## 3. 构建结果

```
Platform:      iceland
DSC:           Platforms/OnePlus/icelandPkg/iceland.dsc
Arch:          AARCH64        Toolchain: CLANGPDB      Target: RELEASE
Build time:    00:00:10（增量）/ 00:01:56（全量）
Return Code:   0x00000000     PROGRESS - Success
Images Verified: 0050
```

**FV 空间（关键约束）**：

```
FVMAIN          [99% Full] 9011200 total, 9007584 used, 3616 free
FVMAIN_COMPACT  [46% Full] 3145728 total, 1461992 used, 1683736 free
```

> ⚠️ **`FVMAIN` 只剩 3,616 字节（0.04%）**。任何新增模块都会溢出。要加功能必须先裁剪（例如去掉未使用的 QcomPkg 驱动）或调大 `FD_SIZE`（但 0xC6900000+0x300000 的上限由分区布局决定，不能随意改）。

**FD 头校验**：`_FVH`@0x28、`FileSystemGuid 8c8ce578-...`、`FvLength 0x300000`、`Attributes 0xcfeff`、`HeaderLength 72`、`Checksum 0xacab`、`Revision 2`、16 位字累加和 = 0x0 ✅、768 个 4K 块。

**模块规模**：APRIORI 89 + DXE 89 + FDF 内联 9，FVMAIN 内 106 个 FFS，构建出 150 个 `.efi`。

---

## 4. 与真机的差异（刷机前必读）

真机 `boot_b` 头（`opd2511-port/evidence/real_boot_b_hdr.bin`）vs 我们的 `Mu-iceland.img`：

| 字段 | 真机 boot_b | Mu-iceland.img | 影响 |
| --- | --- | --- | --- |
| magic | `ANDROID!` | `ANDROID!` | ✅ 一致 |
| `kernel_size` | 42,166,784 | 3,274,873 | 正常——真机是完整内核，我们是 UEFI FD |
| `ramdisk_size` | 0 | 5 | ⚠️ `Resources/ramdisk` 是 5 字节 dummy（内容 `dummy`），**不是真 initrd** |
| `header_version` | 4 | 4 | ✅ 一致 |
| `header_size` | 1584 | 1584 | ✅ 一致 |
| `cmdline` | 空 | 空 | ✅ 一致 |
| `signature_size` | 0 | 4096 | ⚠️ 见下 |

**关于 `signature_size=4096`**：`mkbootimg.py:568-580` 在无 `--gki_signing_key`/`--gki_signing_algorithm` 时写入 `BOOT_IMAGE_V4_SIGNATURE_SIZE` 个 0 并补页。该函数 docstring 明确说明：

> "It will not be used by the device bootloader at boot time. The bootloader should only verify the boot vbmeta at the end of the boot partition."

即**仅 VTS 校验用，bootloader 不验**，预计不影响启动，但属未验证项。

**分区尺寸**：`boot_a`/`boot_b` 各 96 MiB，`init_boot_*` 各 8 MiB。我们的 img 仅 3.29 MB，`fastboot flash boot` 会自动处理补齐。

---

## 5. 未做 / 未验证

| 项 | 说明 |
| --- | --- |
| **真机启动** | 全程只读，未向设备写入任何字节。用户明确要求不刷机。 |
| **显示驱动** | `USE_CUSTOM_DISPLAY_DRIVER = 0`，走通用 framebuffer。真机面板为 `XN251_P_D_A0024`，`RawFiles` 里虽有对应 XML 但未启用。 |
| **ACPI** | `iceland.dsc` 中 AcpiTables.inf 被注释掉；`Silicium-ACPI` 已拉取但未接入。 |
| **DTB 精修** | 现用 blob 是真机 Android 运行时 FDT 的完整 dump（1.85 MB，含 `__symbols__`），建议用 `dtc` 裁剪后再定稿。 |
| **BootShim 诊断代码** | `BootShim.S` 当前 HEAD 含 "X9U-IOS DIAG" 红屏代码（`ldr x9, =0xFC800000`，1440×3168 刷红）。刷入后会**先刷红屏再跳 FD**，属预期调试行为。 |

---

## 6. 环境备忘（复现用）

- WSL 发行版 `Ubuntu-24.04`，仓库 `~/opd2511/uefi-iceland`
- **必须用 venv python**：`~/opd2511/venv/bin/python3`。系统 `python3` 缺 `edk2toolext`，会在 `DeviceBuild.py:14` 直接崩。
- 构建命令：
  ```bash
  cd ~/opd2511/uefi-iceland
  ~/opd2511/venv/bin/python3 build_uefi.py -d iceland -r RELEASE
  ```
- Windows 侧可读 `//wsl.localhost/Ubuntu-24.04/home/hh/opd2511/uefi-iceland/`，但**写会失败**（`GetFileSecurityWIO`）。改文件须走 WSL 内脚本。
- 已知无害告警：`cp: cannot stat '.../DxeMain/DEBUG/*.pdb'` + `make: [DxeCore.efi] Error 1 (ignored)`——RELEASE 无 pdb，EDK2 自行忽略。

---

## 7. 本次改动的文件清单

仓库内（`~/opd2511/uefi-iceland`）：

```
M  Platforms/OnePlus/icelandPkg/DeviceBuild.py          Binaries 不再作为子模块校验
M  Platforms/OnePlus/icelandPkg/iceland.dsc             SMBIOS 标识改为 Pad 5 Pro/OPD2511
M  Platforms/OnePlus/icelandPkg/iceland.dec             清 BOM
M  Platforms/OnePlus/icelandPkg/Include/{APRIORI,DXE,RAW}.inc   清 BOM
M  Platforms/OnePlus/icelandPkg/Library/*/*.inf         清 BOM
M  Platforms/OnePlus/icelandPkg/FdtBlob/Source.txt      机型名更正
M  Resources/Configs/iceland.toml                       清 BOM
M  build_uefi.py                                        patch/幂等/try-finally（备份 .bak）
?? Binaries/iceland/                                    新提取，59 INF / 6.3 MB
?? Resources/DTBs/                                      新建，含 iceland.dtb
?? Resources/MuPatches/                                 新建，4 个补丁
```

工作区（`opd2511-port/`）：`tools/` 下 30+ 个脚本、`evidence/` 下设备取证、`out/` 下构建日志与 FD。

---

## 8. 附：Binaries 来源取证

`Binaries/iceland/` 的 59 个 `.efi` 全部逐字节来自本机 `uefi_b` 分区，取证方法与完整清单见独立文档 [BINARIES来源取证报告.md](BINARIES来源取证报告.md)。

摘要：
- `uefi_b.img`（5,242,880 B）中在 `@0x55268`、`@0x106528` 处各有一个 LZMA 流，分别解出 `dec_A.bin`（4,710,408 B）与 `dec_B.bin`（4,067,336 B），共含 115 个 PE/TE 模块。
- 与 `Binaries/iceland` 比对：直接 SHA256 命中 44 个；另 15 个因 vendor UI 名为内部短名（`DALSys`、`DALTLMM`、`I2C` 等），改用 INF 的 `FILE_GUID` 定位后 SHA256 命中。**合计 59/59，名称匹配但内容不同 0 个，无法匹配 0 个。**
- `uefi_a` 槽解出的 FV 与 `uefi_b` 内容不同（a/b 槽固件版本不同），`Binaries/iceland` 用的是 **b 槽**。
- 同目录的 `.inf` 来自 `Project-Silicium/Device-Binaries` 的 `infiniti` 模板（GUID 全部匹配），`.depex` 与 `RawFiles/` 来自同一 FV。
