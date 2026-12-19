# UniXNU SM8850P common support (OPD2511 bring-up candidate)

Format 2 SoC repository for Qualcomm **SM8850P (CanoeP, Snapdragon 8 Elite Gen 5)** as used by the OPPO Pad 5 Pro / OnePlus Pad 3 Pro family (OPD2511, 12 GB + 256 GB).

## Contents

- `soc.toml` — Format 2 SoC profile; selects only `ArmCpu` and `ArmDTPlatform`. Board drivers for Adreno 840, display, audio, touch and Wi-Fi stay in the device repository, so this SoC repository adds no competing component implementations.
- `configs/sm8850.config` — minimal `CONFIG_XNU_NATIVE_ADRENO=y` fragment, mirroring `UniXNU-sm8550-common`.
- `dts/sm8850.dtsi` — 8-core Oryon V3 MPIDR map, PSCI, architected timer, GICv3, debug serial, UFS 4.1, Adreno 840 / GMU / GPU SMMU nodes. Provenance is itemised in `handoff/sm8850_dts_audit.md`; no values were copied from `sm8550.dtsi`.
- `patches/xnu-12377/` — xnu-12377 SoC patch series:
  - `sheng-platform-power.patch` — guarded `XNU_SHENG_PMGR` call; required context for the OS `zzz-boot-progress.patch`. Config remains unset for iceland, so it compiles out.
  - `ptrauth-string-discriminator.patch` — Linux/upstream-LLVM compatibility for Apple clang's four-argument `__ptrauth(..., "authenticates-null-values")`.
  - `native-smp-secondary.patch` is intentionally omitted: upstream `UniXNU@5bb4488` already carries the AFF0..AFF2 / 16-CPU fix.

## Verification notes

- This repository was reconstructed offline for OPD2511. `evidence/dtree.tar` in the handoff package contains only a symlink, so several DTS entries are corroborated by UniXNU-iceland driver sources or same-SoC OPD2513 FDT and flagged as not OPD2511-local in the audit. Re-verify those entries before any device write.
- Device-specific adaptation for OPD2511 lives in the `UniXNU-iceland` working copy and is exported as `handoff/opd2511_iceland.patch`.
