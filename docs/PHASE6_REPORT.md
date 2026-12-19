# OPD2511 macOS 27.3 Phase 6 完整外设内核编译报告（供 Antigravity 终审）

- 日期：2026-12-19（Asia/Shanghai）
- 范围：OPPO Pad 5 Pro `OPD2511`（SM8850P，12 GB + 256 GB）的 `iceland_macos_defconfig` **离线 WSL2 全量编译、链接、预链接、POST 密封与 boot v4 镜像打包**。
- 约束执行：**全程未执行任何真机写入/刷写/重启命令**；未运行 `adb`、`fastboot`、`dd` 写设备；仅读写 WSL 文件、构建缓存、`inputs/` 固件和项目内输出目录。
- 状态：任务 1/2/3/4 的离线自动化验收 **PASS**；**硬件未启动验证**，最终镜像交由审核 AI 与用户终审后再决定是否刷机。

## 0. 交付物（精确大小与 SHA-256）

| 交付物 | 字节数 | SHA-256 |
|---|---:|---|
| `out/OPD2511-Phase6-full-kernel.macho` | 143,048,704 | `b4b4db808545d7dbfdd47722546d89ef72706404b0147a48620622b61b72c6b9` |
| `out/OPD2511-Phase6-full-kernel.macho.adt` | 21,140 | `49c7ca6ffcca1989edeaf9a814c13695c8a3bff95b1fbe513d23004c924806b0` |
| `out/OPD2511-Phase6-full-kernel.macho.crypto-hmac.json` | 344 | `ffa16d38cf929e859e6ff54df7e9b78ad647542bc2916cb5ae819d02dc1c7b08` |
| `out/OPD2511-Phase6-V1.img` | 43,053,056（41.059 MiB） | `aab7eacd314f02231c2a3f676510b94aa36fa8878937a4363e9127c52feeeaa1` |
| `handoff/phase6/PHASE6_REPORT.md` | 本报告 | — |
| `handoff/phase6/patches/` | 5 个 patch 文件 + 说明 | 见 §2.4 |

内核类型：`Mach-O 64-bit arm64e (caps: PAK00) filetype=12 (MH_FILESET)`，94 个 load command。  
POST HMAC 字段（`__fips_hmacs`，32 B）：`7663ed247adfe204eabf2a8e252743b2be8ffedfa0d9627217a435ec6bd9aaed`。  
密封报告：`runtime_selftests_executed=false`（运行时自检必须在真机/启动环境执行）。

## 1. 起点、环境与必须披露的事件

- WSL2：`Ubuntu-24.04`，工作区 `/home/hh/opd2511/unixnu-ws/`，工具链 `/opt/unixnu-linux`（clang-24、ld64-956.6、migcom、iig、lzfse）。
- 构建前对目标目录执行了：`rm -rf out/iceland/macos-27.3-26C5035r/iceland_macos/tree/build`，旧日志先备份至 `handoff/phase6/logs/old_iceland_macos_logs/`；`iceland_macos` 的全部对象/归档均由修复后的 `arm64e` 标志重新编译。抽查 `IOPlatformExpert.cpo.json` 与 archive-11/12 编译日志均含 `-fptrauth-function-pointer-type-discrimination`。
- 保留的 Stage-3 修复原样保留（`UniXNU/scripts/unixnu/{kernel.py,devicetree.py,patches.py}`、`scripts/linux/prepare-xnu.py`、`scripts/linux/iig-pac-wrap.sh` 及设备补丁）；`git diff` 见 `patches/unixnu-stage3-preserved.patch`。
- **必须披露的侧效应**：第一次清库重编时 `unixnu` 沿用了记住的旧配置 `opd2511_bringup`，启动了基线 `out/iceland/macos-27.3-26C5035r/opd2511_bringup/tree` 的构建；它重跑了 bootstrap/部分归档并在缺少 `libBringupStubs.a` 的链接阶段退出。该次操作**没有删除或改写任何 `out/OPD2511-Stage3-*` 交付镜像**；但刷新了 `opd2511_bringup/tree` 内部分日志/脚本副本与 `logs/`，此为基线目录的非预期写入，如实记录。随后执行 `./unixnu defconfig iceland_macos_defconfig -D ../UniXNU-iceland` 显式切换目标，后续所有构建只写 `iceland_macos`。基线 `out/OPD2511-Stage3-V12.img`（30cc5214…）与 `out/OPD2511-Stage3-kernel-v12.macho`（a1b83021…）仍在原处未被此次 Phase6 改写。
- 新增/修改的构建脚本、日志和中间产物均在 `handoff/phase6/` 或 `out/`；没有向任何 Git 仓库提交二进制或固件。`inputs/` 未修改。

## 2. 修改文件清单与 diff 摘要

### 2.1 UniXNU（主仓，HEAD `5bb4488`；Stage-3 修复，全部保留）

`git diff HEAD --stat`：`4 files changed, 35 insertions(+), 6 deletions(-)`，另有未跟踪新文件 `scripts/linux/iig-pac-wrap.sh`（39 行）。

| 文件 | 变更目的 |
|---|---|
| `scripts/unixnu/kernel.py` | arm64e 目标三元组、`-fptrauth-function-pointer-type-discrimination`、`IIG=iig-pac-wrap.sh`、`CCC_OVERRIDE_OPTIONS` 兼容警告关闭 |
| `scripts/unixnu/devicetree.py` | `hardware_properties()` 对每个 `phandle` 同步输出 `AAPL,phandle`（修复 `intc` 的 `AAPL,phandle=1`） |
| `scripts/unixnu/patches.py` | 离线复用已恢复的 Apple 头文件（`EXTERNAL_HEADERS`、`iokit/DriverKit`），零网络依赖 |
| `scripts/linux/prepare-xnu.py` | Linux 工具链兼容（arm64e / iOS 27.0 的 `libcc_kext.a` 等） |
| `scripts/linux/iig-pac-wrap.sh`（新增） | 调用原版 iig，并对生成的 `.iig.cpp` 中 `SimpleMemberFunctionCast` 做 `ptrauth_auth_and_resign` 类型鉴别修复 |

### 2.2 UniXNU-iceland（设备仓，HEAD `4600ec2`）

`git diff HEAD --stat`（不含未跟踪新文件）：`15 files changed, 285 insertions(+), 61 deletions(-)`；`board.toml`、`configs/opd2511_bringup_defconfig`、先前重基过的设备补丁与 `dts/iceland.dts` 的 Stage-3 内容保持；此前已有的 `series` 调整未回退。

| 文件 | 本次 Phase 6 变更 |
|---|---|
| `package/touch/build_touch.py` | `NativeHidInput.cpp` 编译增加 `-I package/touch/compat`，并 `require` 三份公开头存在；未改驱动源码、未跳过 `NativeHidInput.o` |
| `package/touch/compat/IOKit/graphics/IOGraphicsTypes.h`（新增） | Apple OSS IOGraphics 公开头，76,481 B，SHA-256 `e7221e3a52e4e9d880f2ea89880d33fa0fb3df00997276d7e723ea3a698cda46` |
| `package/touch/compat/HIDDriverKit/IOHIDDevice.h`（新增） | 用固定 iig（`--framework-name HIDDriverKit --deployment-target 27.0`）从 `IOHIDFamily-2238.120.5` 的 `HIDDriverKit/IOHIDDevice.iig` 生成，15,068 B，SHA-256 `26c9de94665f58edc6020e1d50290c718b7ecdfacf5f580a6d72f5aabc7b9f18` |
| `package/touch/compat/HIDDriverKit/IOHIDDeviceTypes.h`（新增） | `IOHIDFamily/IOHIDFamily/IOHIDDeviceTypes.h` 原样副本，9,142 B，SHA-256 `1cd972c2cbaa12e32e4fc2e057843105f8880c82b1e513fe9038017ac3d9b8a9` |
| `package/wifi/IcelandWifiRuntime.cpp` | 为 `nw_wifi_events` 新增的可选 `rx_packet_ex` 字段补 `nullptr`（保持此前 RX 行为） |
| `package/wifi/IcelandWifiNet.cpp` | `nw_wifi_events` 同样补可选字段；按上游 `WifiScan.h` 128 项通道扫描把 `kScanReqMultiple` 名字解析区从 `out.raw+0x600` 移到 `out.raw+0x900`，并更新 static_assert |
| `package/build-iceland-adreno840.py` | 四个 GPU 固件 SHA-256 校验值由 OPD2513 参考值改为 `inputs/gpu-fw/` 的 **OPD2511 真机固件**（见 §4）；同时保留原有 defconfig 开关 |
| `package/build-iceland-legacy-display.py` | 编译新的 `IcelandOptionalCompat.cpp`，加入 `libNativeLegacyDisplay.late.a` 和 build-report 源清单 |
| `package/IcelandOptionalCompat.cpp`（新增） | 为 link 需要、但 OPD2511 Phase6 V1 未提供的 sheng 可选钩子提供保守定义（见 §4.3）；不替代任何外设驱动 |
| `package/KeyStoreProbe.cpp` | 增加 `native_aks_per_user_not_found` / `native_aks_soft_screen_lock`（macOS 默认行为，boot-arg 可关）与 `native_aks_call_detail`（诊断扩展；基础 selector 计数已由 `native_aks_call` 记录） |
| `package/IcelandSourceStorage.cpp` | 实现 `native_ufs_store_readv`：校验所有 run 后逐个调用真实 `native_ufs_store_read`（顺序 readv；与 sheng 的禁用并发模式等价） |
| `package/legacy-display-26C5035r.json` | 增加 `_native_legacy_relbufinfo_notify_dispatch` 原始地址绑定 `0xfffffe000ac2e780`（同 `26C5035r` kernelcache，取自 `UniXNU-sheng/scripts/legacy-display-26C5035r.json`） |
| `dts/iceland.dts` | 启用并导出 `gpu`/`gmu`/`gpu-smmu`（`status="okay"`、`unixnu,adt-name`）；新增 `display`（`qcom,mdss_mdp`，`0x09800000/0x001c9000`）与 `touch`（`novatek,nf_nt36536`，`0x01a80000/0x4000`）ADT 硬件节点 |
| `patches/xnu-12377/iceland-board-ufs-pac.patch` | 256 GB/512 GB 动态 GPT 边界改造（详见 §5） |

未跟踪新目录 `package/touch/compat/` 含上述三份头。`package/touch/__pycache__` 等运行缓存不属于交付改动。

### 2.3 UniXNU-sheng 与 Ath12kWifi（构建适配，非固件/功能魔改）

- `UniXNU-sheng`（HEAD `6631a6b`）：`scripts/build-ath12k-wifi.py`（Linux 下改用 `/opt/unixnu-linux/llvm/bin/clang` 与 `/usr/bin` 的 LLVM nm/objcopy；arm64e 时插入 `-fptrauth-function-pointer-type-discrimination`；支持 `ATH12K_SKIP_FETCH=1`）。`git diff HEAD --stat`：`1 file changed, 14 insertions(+), 4 deletions(-)`。
- `UniXNU-sheng/drivers/Ath12kWifi`（HEAD `b5c542a`）：
  - `tools/fetch-sources.py`：新增 `ATH12K_LINUX_ARCHIVE=1` 归档校验模式（验证解压的 Linux 源目录及全部 required 文件哈希；跳过仅用户态需要的 FreeBSD sparse checkout；supplicant 仍按锁定归档严格校验）。
  - `tools/apply-ath12k-patches.py`：优先 `git apply --check` + `git apply`，失败回退 GNU patch（GNU patch 2.7.6 对 `ath12k-dp-bank-profile-null.patch` 的 `dp.c` 第 2 段出现 fuzz=0 误报；原始上下文逐字节一致且 `git apply --check` 通过）。没有修改任何 Ath12k 驱动行为补丁内容。
  - 该子模块的 `deps/`、`out/`、编译对象和 `tools/__pycache__/` 不入库/不作为交付补丁。
- **纯文本补丁集合**：`handoff/phase6/patches/`
  - `unixnu-stage3-preserved.patch`（7,277 B）
  - `unixnu-iceland-full.patch`（140,106 B，含未跟踪的 compat 头/源文件）
  - `unixnu-sheng-ath12k-linux-adapt.patch`（7,206 B）
  - `iceland-board-ufs-pac.patch`（36,963 B，修改后的 XNU UFS 补丁单独副本）
  - `iceland-optional-compat.patch`（2,696 B，新增可选钩子源文件单独副本）

仓库状态/统计完整输出：`handoff/phase6/logs/repos_status.log`。

## 3. 任务 1：archive-11 修复与真实编译

### 3.1 根因与验证

1. 旧失败日志只有一条真实错误：clang 前端 `Command failed (-6)`，随后在 `RecordLayoutBuilder.cpp:3439` 触发 `Assertion !D->isInvalidDecl()`。该 assertion 是**缺头后继续解析非法声明**的次生现象。
2. 用旧命令 + 修复后的 `arm64e` 标志重放（`handoff/phase6/scripts/repro_hid.py`）：先报 `'IOKit/graphics/IOGraphicsTypes.h' file not found`；从 Apple 开源 `apple-oss-distributions/IOGraphics` 的 `IOGraphicsFamily/IOKit/graphics/IOGraphicsTypes.h`（`main`，`IOGRAPHICSTYPES_REV 76`）取得公开头后，下一处报 `'HIDDriverKit/IOHIDDevice.h' file not found`。
3. HIDDriverKit 头不在 IOHIDFamily 开源树中；按 Apple XNU 的 iig 规则用固定 iig 从 `HIDDriverKit/IOHIDDevice.iig` 现场生成 `HIDDriverKit/IOHIDDevice.h`（同时原样带入公开 `IOHIDDeviceTypes.h`）。这两步**仅补公开头/生成公开头，未改驱动源码**。
4. 补到头后，单独重放 `NativeHidInput.cpp` 编译返回 **0**；随后清空 `tree/build` 的全量构建证明：`NativeHidInput`、触控、USB、音频、Wi-Fi、蓝牙、电源全部用真实源编译通过。未使用 `-fno-error`、未跳过 `NativeHidInput.o`、未使用编译器 workaround。
5. 三份头同时固化到 `package/touch/compat/` 并接入 `build_touch.py` 的 `-I`，因此 `.cache` 清空后仍可离线重建；当前 `fakeroot` 内也留有同一份。

### 3.2 archive-11 其他阻塞与修复

- **Ath12kWifi 预编译对象缺失**：`package/wifi/build_wifi.py` 报 `Missing compiled Ath12kWifi objects in /home/hh/unixnu-out/iceland/ath12k-wifi-macos27`。
  - 用官方 `cdn.kernel.org` 并行使能下载 `linux-7.0.14.tar.xz`（157,262,664 B，SHA-256 `de9999b784d2293f00d39c62d8f92a08ab8a54bc4e80ffd250a0c09cb07a0f98`，与官方 `sha256sums.asc` 一致、`xz -t` 通过）；与 lock 的 commit `458c6079fc1d41d564c37679c8ace02cd83ee817` 对应。
  - `wpa_supplicant-2.12.tar.gz`（4,247,413 B，SHA-256 `08e23937e16d0155e55cab2b51f51fbe10d80a1aa91c4e15442645059b737ef6`，与 lock 一致）。
  - 按 lock 的 required 文件集合校验后解压到 `drivers/Ath12kWifi/deps/{linux,wpa_supplicant-2.12}`；FreeBSD 依赖仅用于用户态，不在 kernel object 编译路径中，归档模式下跳过。
  - 用固定 LLVM24 交叉编译：`ath12k_compile_rc=0`，产出 **128 个 Ath12kWifi 对象**（含 `build-report.json`；`archive-11` 报告 `IcelandWifi ... 130 objects` = 2 个板级运行时对象 + 128 个 Ath12kWifi 对象）。`ath12k_compile.log`、`ath12k_prepare.log` 已保存。
- **`ath12k-dp-bank-profile-null.patch` 在 `dp.c` hunk 2 失败**：已确认源上下文与补丁旧行逐字节一致（独立脚本比对 14 行全等）；改用 `git apply --check`/`git apply` 成功，7 个后续补丁仍可应用；`prepare.sh` 最终 `prepare_rc=0`。这是 Linux `patch 2.7.6` 的工具行为，不涉及驱动功能变更。
- **`IcelandWifiRuntime.cpp` / static_assert 失败**：
  - 新 `nw_abi.h` 的 `nw_wifi_events` 末尾新增可选 `rx_packet_ex`；两张板级事件表缺少该字段 → 补 `nullptr`。
  - 新 `WifiScan.h` 把 `SHENG_WIFI_SCAN_CHANNELS_READ` 提到 128，`kScanReqMultiple` 请求实际需要 2068 B，原解析区偏移 0x600 (1536 B) 的 `static_assert` 失败（`1536 >= 2068`）→ 同步上游 sheng 的 `0x900`（2304 B；`Out.raw` 为 10,240 B，静态断言保证仍有余量）。
- 最终 archive-11 日志成功行（`iceland_macos/logs/archive-11-build-iceland-legacy-display.log`）：
  - `SUCCESS IcelandTouch+IOHIDDevice (26C5035r): 1 HID vtables, 76 IOHIDDevice bindings, NT36536 FW 258176 B`
  - `SUCCESS IcelandUsb DWC3 XDCI+XHCI (26C5035r): 297 bindings`
  - `SUCCESS IcelandAudio+ADSP+6xTFA98xx+HALService (26C5035r): 15 objects`
  - `SUCCESS IcelandWifi Phase 1-3 PCIe0+WCN7860+SMMU+Ath12kWifi+IcelandWifiNet (26C5035r): 130 objects`
  - `SUCCESS IcelandBluetooth QUP3-SE5+/dev/cu.BLTH (26C5035r): 2 objects`
  - `SUCCESS IcelandPower (PSCI+SCMI-CpuFreq+SOCCP-Battery+SPMI-Buttons+WCN-Pwr+KTZ8869-BL+SC8547D-SVOOC): 7 objects`
  - `SUCCESS NativeLegacyDisplay+AKS+AES (26C5035r): 31 owned, 258 native, 213 Legacy + 11 AES bindings -> ...libNativeLegacyDisplay.late.a (9844216 B)`

## 4. 任务 2：archive-12、完整外设链接

### 4.1 Adreno 840 固件校验（仅真机输入哈希修正）

`build-iceland-adreno840.py` 原先固化的 4 个 SHA-256 属于 OPD2513 参考板/16 GB 版本，不等于本机 OPD2511 真机 `inputs/gpu-fw/`（清单 `handoff/phase1_firmware_manifest.txt`）；本次改为 OPD2511 实际文件哈希，**未改任何 GPU 驱动逻辑、未替换固件内容**：

| 固件（`inputs/gpu-fw/`） | 字节数 | OPD2511 SHA-256（新校验值） |
|---|---:|---|
| `gen80200_gmu.bin` | 114,231 | `259c6a9f3b59333da4d99a966dc313853b571989b35022464ceb38e9aaef4e8c` |
| `gen80200_sqe.fw` | 123,220 | `cc4d416207c3a3553d5def208c77abcd50d7cf7948a12045247160a6600e65a9` |
| `gen80200_aqe.fw` | 31,940 | `e5c3ac2a5e2faf3a240479caf17c4c8d41a33a52786022d2cba0e4de411003a1` |
| `gen80200_zap.mbn` | 12,088 | `feefc05b38573f16ee9d862ffbd5c92a4a1a4e0b35baeff120763792ab2f73bb` |

archive-12 成功输出：`SUCCESS Adreno840 (OPD2513 pure UniXNU): 36 objects -> .../build/adreno740/libAdreno740.a (3422112 B)`。

### 4.2 完整链接修复（第六/七次构建）

最终链接曾报 16 个未定义符号；逐项解决如下：

| 符号组 | 处理（真实语义） |
|---|---|
| `native_legacy_relbufinfo_notify_dispatch` | 在 `legacy-display-26C5035r.json` 补回 26C5035r 原内核地址 `0xfffffe000ac2e780`；由 ABI 绑定 asm 跳转原 `IOMobileFramebufferLegacy::relbufinfo_notify_dispatch`，不是新造实现 |
| `native_ufs_store_readv` | 在 `IcelandSourceStorage.cpp` 新实现：校验 runs（最多 16 个、非空、bounds 基于动态 `g_data_store_sectors`）后逐个经 `native_ufs_store_read` 读真实 UFS；任一段失败返回 0（安全 fail-closed）。无并发 pipe 加速，与 sheng 的 `unixnu_ufs_readv=0` 路径等价 |
| `native_aks_per_user_not_found`、`native_aks_soft_screen_lock`、`native_aks_call_detail` | 从 sheng `package/KeyStoreProbe.cpp` 移植两个 macOS 默认策略（boot-arg `aks-user-notfound` / `aks-screen-lock` 可覆盖）；`call_detail` 为诊断扩展，基础计数已由 `native_aks_call` 记录，此构建不额外记录 ring（不提供假驱动） |
| `arm64_platform_idle_enter_hook`、`arm64_platform_idle_resume_hook` | `IcelandOptionalCompat.cpp` 提供 NULL 指针存储；`ArmCpu::start` 可按原逻辑写入自己的 PSCI idle 回调；未导入 sheng 的 PSCI idle 补丁，故本内核 idle 仍走 WFI 路径 |
| `sheng_system_sleeping` | 定义为 0（未引入 sheng 平台 sleep 协调器；OPD2511 Phase6 V1 不声称系统休眠支持） |
| `sheng_sched_has_active_gpu_render`、`sheng_sched_note_gpu_client_thread` | 返回 false / 空操作（未启用 sheng edge-prime 调度补丁；等价于原可选钩子缺失） |
| `sheng_gpu_note_display_wait` | 空操作（未启用 sheng GPU DCVS governor；不影响 NativeAdreno/GPU 驱动自身电源序列） |
| `sheng_display_standby_notify`、`sheng_display_standby_wait_awake` | 空操作（未引入面向 SM8550 的 `ShengDisplayStandby.cpp`；保留 NativeLegacyDisplay 既有电源路径） |
| `sheng_dpu_vblank_register`、`sheng_dpu_vblank_arm`、`sheng_dpu_vblank_last_abs` | 注册返回 `-1`（unsupported），使 `gopHwVblank` 保持 false，NativeLegacyDisplay 继续使用自带软件 vsync timer；arm 空操作、last_abs 返回 0 |

上述可选钩子定义全部集中在新文件 `package/IcelandOptionalCompat.cpp`，逐项注明原因；它们是**链接期弱可选跨板钩子的保守缺省**，不冒充或替代显示/触控/网络/GPU/UFS 驱动。所有外设驱动来自真实源归档：

- 链接前显式 `force_load` 的归档：`libArmCpu.a`、`libShengUfs.a`（即 `libIcelandSourceStorage.a` 拷贝）、`libAdreno740.a`、`libNativeLegacyDisplay.late.a`、线程/其他组件等。
- **没有**注入 `libBringupStubs.a`；最终内核 `llvm-nm -m` 搜索 `bringup_stubs|opd2511_bringup_stubs|opd2511_bringup` 的匹配数为 **0**。
- 最终 `prelink.log`：`unresolved closure references: 0; stubbed functions: 0`。
- 预链接前后 kernel 均为 143,048,704 B；最终 `out/...macho` SHA-256 为 `b4b4db80…`（与 run7 构建日志末行、密封 JSON 一致）。

## 5. 任务 3：256 GB `sda16 (unixnu)` 动态 GPT 适配

仅对设备补丁 `patches/xnu-12377/iceland-board-ufs-pac.patch`（其新增的 `pexpert/arm/pe_kprintf.c` UFS 引擎）做外科手术式修改；**原 170 个前置补丁保持逐字不变**（新补丁仅替换 `pexpert/arm/pe_kprintf.c` 段落，其他 6 个文件的原 hunk/index 原样保留）。

### 5.1 实现要点

1. **删除编译期 512 GB 常量** `OPD_UNIXNU_FIRST_LBA=45801216` / `OPD_UNIXNU_LAST_LBA=124444415` / `OPD_UNIXNU_SECTORS`；改为运行时变量：
   - `static uint64_t opd_unixnu_first_lba, opd_unixnu_last_lba;`
   - 辅助函数 `opd_unixnu_sectors()` 仅在该分区已验证且 `last >= first` 时计算 `last - first + 1`，否则返回 0。
2. **`opd_verify_gpt_locked()`** 每次执行先清空 unixnu 验证状态/边界/`data_min`（fail-closed）。解析 LBA2 中 GPT Entry #16（index 15）后按等价且防溢出的条件采纳：
   - 分区名 UTF-16 精确等于 `"unixnu"`；
   - `ux_first >= 4444908`（`OPD_UNIXNU_MIN_FIRST_LBA`）；
   - `ux_last < blocks`（`blocks` 来自 READ CAPACITY(16) 返回值 +1）；
   - `ux_last > ux_first && (ux_last - ux_first) > 262144`（`OPD_UNIXNU_MIN_SPAN_SECTORS`，严格大于 1 GiB 的扇区数）。
   满足即 `opd_unixnu_first_lba = ux_first; opd_unixnu_last_lba = ux_last; opd_unixnu_verified = true;`。256 GB 实际 `blocks=61,853,696`、`ux_first=4,444,908`、`ux_last=61,853,690`、span `57,408,782`，满足条件；512 GB 旧值（45,801,216..124,444,415）在 512 GB 容量上同样满足（向后兼容）。
3. **写边界保护**（`opd_write_lba_allowed()`，被 `opd_ufs_write10_bounded()` 和 SCSI WRITE(10) 命令路径共同调用）：
   - rawdump 仍仅允许 `OPD_LOG_FIRST_LBA=49736` 起的前 `2048` 扇区（8 MiB）且要求 `opd_gpt_verified`；
   - unixnu 仅当 `opd_unixnu_verified`，动态 `last >= first`，`data_min >= first`，`data_min - first >= 256`，`data_min <= last`，`lba >= data_min`，`lba <= last`，且 `cnt <= last - lba + 1` 时允许；全部为无溢出写法；
   - 未验证、验证失败、范围异常时一律返回 false；未放宽 rawdump 或 unixnu 任何边界。
4. **`opd_ufs_unixnu_init()`** 返回动态采纳的 `first_lba/last_lba`（持锁期间快照后释放）；**`opd_ufs_unixnu_set_data_min_rel_lba()`** 用动态 `opd_unixnu_sectors()` 校验 `min_rel_lba >= 256 && < total`，否则将 `data_min` 清零（禁止写入）；读/写 API 的总量校验及基址 `first_lba + rel_lba` 全部动态；`opd_ufs_unixnu_gpt_check()` 改为委托同一个 `opd_verify_gpt_locked()`。
5. **驱动侧核查**：grep `45801216|124444415|4444908` 在 `UniXNU-iceland/package/`、`IcelandUfs.cpp`、`IcelandSourceStorage.cpp` 及其他补丁中均已无硬编码；`IcelandUfs`/`IcelandSourceStorage` 原本使用 `g_unixnu_first_lba = out_first`、`g_unixnu_last_lba = out_last` 并动态计算 `g_unixnu_total_sectors`，无需额外改值。仅新增 `native_ufs_store_readv`（见 §4.2）。
6. 驱动 `IcelandSourceStorage.cpp` 中 `g_data_store_rel_lba` 的安全下限仍由 `opd_ufs_unixnu_set_data_min_rel_lba` 设置，读写仍经动态范围校验。

### 5.2 补丁验证

`handoff/phase6/logs/gpt_patch_verify.log`：

```
new patch applies cleanly on 170-patch base
check pe_kprintf sha: 1873285a05897e24e672a0dc2793ef79794a05becc929d41e4aebebabf1a42fd
work  pe_kprintf sha: 1873285a05897e24e672a0dc2793ef79794a05becc929d41e4aebebabf1a42fd
applied 7 patches after target successfully
...
```

并在第七次完整构建中，`patches.prepare` 用新补丁从 `xnu` 源重新克隆 `xnu-work` 并成功应用全部 **178** 个补丁（run7 日志前部），然后完整编译/链接成功。旧硬编码字符串在整个 iceland 补丁/驱动包中匹配为 **0**（`grep` 无输出）。**未在真机/真实块设备上写任何字节。**

## 6. 任务 4：五项自动化验收（真实输出）

所有原始输出保存在 `handoff/phase6/logs/`：`phase6_validation.log`、`phase6_package.log`、`phase6_package_manifest.json`、`phase6_adt_dump.json`、`pac_corecrypto14_bootstrap.disasm.txt`、`pac_IOService_Dispatch.disasm.txt`。

### 6.1 PAC 符号与指令验证

从最终 fileset 的 `com.apple.kernel` entry（fileoff `0x198000`）按 load command 定位 `__TEXT_EXEC,__text`（addr `0xfffffff00b924000`、fileoff `0x4b67000`）。真实反汇编命令（`aarch64-linux-gnu-objdump -D -b binary -m aarch64`）：

```
  84: d29c9fd1  mov  x17, #0xe4fe     // #58622
  88: d73f0911  blraa x8, x17
```

`_source_corecrypto14_bootstrap` 精确范围 `0xfffffff00bb6b040..0xfffffff00bb6b1d4`（404 B）：`blraaz` 计数 **0**。  
`IOService.iig.cpp`（`tree/build/xnu/ios-obj/DEVELOPMENT_ARM64_BCM2837/iokit/DEVELOPMENT/DriverKit/IOService.iig.cpp`）包含 `ptrauth_auth_and_resign`：**True**（由 `iig-pac-wrap.sh` 在 iig 生成后写入 `SimpleMemberFunctionCast` 三参数类型鉴别版本）。  
`IOService::_Dispatch` 精确范围 `0xfffffff00c0eb494..0xfffffff00c0ecb98`（5892 B，下一符号地址为 `Start_Invoke`）：`pacia` 6 条、`blraa` **0** 条、`blraaz` **0** 条，因此不存在 `pacia` 与紧随 `blraa` discriminator 不一致的指令对。6 条 `pacia` 均为 `pacia x16, x17`，其后的 `x17` 常数与调用经 helper 传递，未发现不匹配的 branch-auth 对。

### 6.2 驱动符号存在性（`llvm-nm -m` 最终 fileset）

| 类别 | 匹配数（示例） |
|---|---:|
| Adreno 840 / NativeMetal | 4：`iceland_adreno840_probe`、`NativeAdrenoGpuContextBringup` 等 |
| LegacyDisplay | 4：`native_legacy_display_probe`、`NativeLegacyDisplay::start` 等 |
| Backlight | 37：`IcelandBacklight` 类、`__GLOBAL__sub_I_IcelandBacklight.cpp` 等 |
| Touch / NT36536 / HID | 9：`iceland_touch_probe`、`iceland_hid_probe`、`map_nt36536_alt/cascade` 等 |
| Wi-Fi / WCN7860 / Ath12kWifi | 4：`iceland_wifi_probe`、`nw_wifi_scan`、`nw_wifi_scan_frequencies` 等（另有 128 个 Ath12kWifi 对象已进 archive-11） |
| Bluetooth | 1：`iceland_bluetooth_probe` |
| Audio | 2：`iceland_audio_probe`、`ShengAudioService` 初始化等 |
| IcelandUfs / SourceStorage | 26：`NativeUfs` 构造函数/`start`/`probe`、`opd_ufs_unixnu_init` 等 |
| `bringup_stubs` / `opd2511_bringup` 桩符号 | **0** |

### 6.3 ADT 检查

- 文件：`out/OPD2511-Phase6-full-kernel.macho.adt`，21,140 B，SHA-256 `49c7ca6f…`。
- `/device-tree/arm-io/intc`：`phandle=0x1`，**`AAPL,phandle=0x1`**（`devicetree.py` 修复生效）。
- 全部存在：`/device-tree/arm-io/{gpu,gmu,gpu-smmu,display,touch,wlan,bluetooth,ufshc,ufsphy}`：
  - `gpu` compatible `qcom,adreno-gpu-gen8-2-1`，reg 含 `0x3d00000/0x40000`
  - `gmu` compatible `qcom,gen8-gmu`
  - `gpu-smmu` compatible `qcom,qsmmu-v500`
  - `display` compatible `qcom,mdss_mdp`，reg `0x09800000/0x001c9000`（DPU 13.0）
  - `touch` compatible `novatek,nf_nt36536`，reg `0x01a80000/0x4000`
  - `wlan` compatible `qcom,wcn786x`；`bluetooth` compatible `qcom,wcn786x-bt`
  - `ufshc` compatible `qcom,ufshc`；`ufsphy` compatible `qcom,ufs-phy-qmp-v4-canoe`
- 内存：`/chosen dram-base=0x8c0000000`、`dram-size=0x200000000`（8 GiB 高 DRAM 连续交接窗口，按 `dts/iceland.dts` 的 12 GB SKU 设计：高窗口 8 GiB，低 DDR 通过 64 个 outside range 交接）、`darwinboot-memory-size=0x180000000`（6 GiB owned memory）；未使用 OPD2513 16 GB 配置。`unique-chip-id=0x123456789abcdef`（仅诊断用固定种子，非量产标识）。
- 用修复后的 `devicetree.py` 从 Phase6 硬件 DTB（新增/启用上述外设节点）重新生成；`handoff/phase6/logs/phase6_adt_dump.json` 为完整属性 dump。

### 6.4 POST 密封

执行命令（在 `UniXNU/scripts` 目录，`UNIXNU_XNU_ARCH=arm64e`）：

```
UNIXNU_XNU_ARCH=arm64e python3 seal-source-crypto-kernel.py \
  <out>/OPD2511-Phase6-full-kernel.macho \
  --kernel-args "-v serial=3 debug=0x14e vc-text=1 boot-progress=2 timebase-hz=24000000 timebase-user=1 acm_fastsim=1 apfs-boot-shim=1 cs-lazy=1 boot-payload-release=1 use_contiguous_hint=0 interrupt-masked-debug-mode=0 sched_preemption_disable_debug_mode=0 opd2513-panic-reboot=1"
```

- kernel args 长度 263 字符，与 `board.toml [payload].kernel_args` 及 V12 payload 的 `unixnu.toml` **逐字一致**。
- `.crypto-hmac.json`：`kernel_sha256=b4b4db80…`、`code_file_offset=0x4920000`、`code_bytes=11660832`、`hmac_file_offset=0x36b920`、`hmac_sha256=7663ed24…`、`static_if_sites_prepatched=0`。
- 验收脚本独立重算 HMAC：`hmac recomputed = hmac field in kernel = 7663ed24…`，`POST_HMAC_OK=True`。

### 6.5 打包 `OPD2511-Phase6-V1.img`

- 干净新建 200 MiB（209,715,200 B）`mformat -F -v ICELANDESP` FAT32（无旧 FAT `mdel`）；用 `mcopy` 放入：
  - `EFI/UniXNU/Payloads/kernel.macho`（143,048,704 B）
  - `EFI/UniXNU/Payloads/kernel.macho.adt`（21,140 B）
  - `EFI/UniXNU/Payloads/kernel.macho.crypto-hmac.json`（344 B）
  - `EFI/UniXNU/unixnu.toml`（670 B，含完整 `iceland` boot args；路径与 V12 模板一致）
  FAT 原始镜像 SHA-256 见 manifest；`mdir -/` 证实无残留旧文件。
- `ramdisk.encode`（TianoCompress UEFI chunks）→ `UNXNFAT1`：**40,894,720 B（39.000 MiB）**，16 字节对齐（`raw_bytes_before_16b_pad=40,894,720`，`pad=0`）；`ramdisk.decode` 回读与 200 MiB FAT 逐字节一致。满足 38–42 MiB 预期范围（V12 为 40,122,704 B；本版因全外设+新 ADT 略大）。
- `BootShim_Phase6`（基于已验证 `stage3_v5/BootShim_V5.S`，仅将 payload 拷贝长度字面量改为 `0x02700100` = 40,894,720，并用 `clang --target=aarch64-none-elf` 重汇编、`llvm-objcopy` 转 binary）：**288 B**，SHA-256 `7a1c297aa42d1ba3b18673b6c5b0d220e48f7c28b41387f3e1556e7597e70510`；字面量验证：FD 拷贝循环 `0x459c00`、payload 地址 `0xAF0000000`、payload 长度 `0x2700100`。
- 拼接：`BootShim_Phase6.bin`（288 B）+ DEBUG_CLANGPDB FD `SILICIUM_UEFI.fd`（3,145,728 B，SHA-256 `90a9e50e…`，与 V12 使用的 FD 相同）+ `UNXNFAT1`（40,894,720 B）= raw 44,040,736 B；`gzip(mtime=0)` 后 41,190,126 B，追加 `evidence/slot_a_rescue_backup/opd2511_live.fdt`（1,849,126 B，SHA-256 `7bd08c1c…`，与 V12 追加 DTB 相同）。
- `mkbootimg.py --header_version 4 --pagesize 4096 --kernel Image.gz-dtb --ramdisk <5-byte "DUMMY">` → 最终镜像：
  - **43,053,056 B（41.059 MiB）**，`< 60 MiB`；
  - **SHA-256 `aab7eacd314f02231c2a3f676510b94aa36fa8878937a4363e9127c52feeeaa1`**；
  - v4 头部：`header_version=4`、`kernel_size=43,039,252`、`ramdisk_size=5`、`os_version=0`、`header_size=1584`、page 4096；布局包含末尾 v4 签名页（4096 B）。脚本回读：kernel field == gzip+live FDT，ramdisk field == `DUMMY`（5 B sentinel，与 V12 相同，不充当 UNXNFAT1 载体）。

## 7. 风险、限制与审核要点

1. **未做真机启动验证**：本阶段只证明离线编译/链接/密封/打包与静态指令/符号/ADT 检查通过；触控、显示、Wi‑Fi、BT、音频、GPU 的实际初始化/时序/崩溃风险需审核后由用户决定受控真机试验。
2. **可选 sheng 钩子保守降级**：`IcelandOptionalCompat.cpp` 中 DPU hardware vblank 被报告为 unsupported，NativeLegacyDisplay 使用其自身软件 vsync timer；未提供 display standby、GPU DCVS governor、sheng sleep/edge-prime 调度和 PSCI idle 回调调用路径。这是 OPD2511 Phase6 V1 的范围限制，不是用桩伪装已实现这些特性；后续要完整省电/待机/性能调度需单独移植适配与真机验证。
3. **`native_ufs_store_readv` 为顺序实现**：功能正确、每段均走真实 UFS 与锁，但没有 sheng 的并发 pipe 优化（对兼容性更保守）。
4. **基线目录侧效应**：见 §1，`opd2511_bringup/tree` 的日志在首次误选配置时被刷新；未改基线 out 镜像，但请审核者知悉。
5. **运行期 POST 自检**：`seal-source-crypto-kernel.py` 仅写入 POST HMAC；`runtime_selftests_executed=false`，不能替代真机启动后的自检通过证明。
6. **许可证/来源**：新增头为 Apple 开源公开头（IOGraphics / IOHIDFamily / iig 生成）；Linux 7.0.14 与 wpa_supplicant 2.12 归档均经官方/锁定 SHA-256 校验；所有固件来自本机 `inputs/`，未提交到 GitHub，未写入设备序列号。

## 8. 关键日志索引（均在 `handoff/phase6/logs/`）

- `repos_status.log`：各仓库 `git status --short`、diff stat、输出文件 SHA-256。
- `build_kernel_full_p6_run1..7.log` / `.exit`：构建迭代全过程；run7 为最终成功（exit 0）。
- `ath12k_fetch.log`、`linux_tarball_download.log`、`linux_extract.log`、`ath12k_stage_sources.log`、`ath12k_prepare.log`、`ath12k_compile.log`：Wi‑Fi 依赖来源与编译。
- `archive-11` 日志：最终权威编译证据（补齐头后成功）。`repro_hid_current.log` 在最后一次成功重放时为空（返回码 0），此前失败重放记录为缺头报错。
- `gpt_patch_verify.log`：动态 GPT 补丁 clean-apply 与后续补丁验证。
- `pac_corecrypto14_bootstrap.disasm.txt`、`pac_IOService_Dispatch.disasm.txt`、`phase6_validation.log`：PAC/符号/ADT/HMAC/镜像验收。
- `phase6_package.log`、`phase6_package_manifest.json`、`phase6_adt_dump.json`。
- `work/`：审计用中间件（V12 payload 检查、`hardware_phase6.dtb`、函数提取字节、compat 源等）；`artifacts/BootShim_Phase6.S/.bin` 保存 shim 源码与二进制；完整 FAT / UNXNFAT1 / `Image.gz-dtb` 中间件在 WSL `/home/hh/phase6-pack/`，其精确大小和 SHA-256 已记录在 `phase6_package_manifest.json`，未重复拷贝到 handoff 以免膨胀。
- `scripts/`：所有本次执行的离线脚本（可重放；不触碰设备）。

**审核结束前请勿执行任何真机刷写；本报告生成后即停止，等待 Antigravity 终审与用户确认。**
