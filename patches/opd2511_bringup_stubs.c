/* OPD2511 minimal Stage-3 bring-up link stubs (not a hardware driver).
 *
 * The upstream ArmCpu/RamBlock sources declare optional hooks with
 * __attribute__((weak_import)); ld64-port requires a definition at link time.
 * Minimal bring-up disables LegacyDisplay/Adreno/sheng power archives, so this
 * archive supplies conservative defaults plus a correct sequential fallback
 * for the optional batched UFS readv fast path.
 */
typedef unsigned int uint32_t;
typedef unsigned long long uint64_t;
typedef _Bool bool;
#define false 0
#define true 1
typedef int boolean_t;
typedef int cpu_id_t;

volatile uint32_t native_legacy_panel_off = 0;
volatile uint32_t sheng_system_sleeping = 0;
/* With XNU_OWNER_DATA_MOUNT=0 the zzy-native-gpu-addon-mount patch omits its
 * definition in kern_exec.c, while security/mac_vfs.c references it
 * unconditionally. Stage 0 = addon flow inactive (minimal bring-up). */
volatile int native_gpu_addon_stage = 0;

boolean_t (*arm64_platform_idle_enter_hook)(cpu_id_t, boolean_t, boolean_t (*)(void)) = 0;
void (*arm64_platform_idle_resume_hook)(cpu_id_t) = 0;

bool sheng_sched_has_active_gpu_render(void) { return false; }

struct NativeUfsStoreRun {
    uint64_t rel;
    uint32_t blocks;
    void *dst;
};

/* Strong provider compiled into libShengUfs.a (IcelandSourceStorage.o). */
extern int native_ufs_store_read(uint64_t, uint32_t, void *);

/* Nonzero means success, matching NativeRamBlock::StoreOps::readv(). */
int native_ufs_store_readv(const struct NativeUfsStoreRun *runs, uint32_t count)
{
    if (!runs || count == 0) return 0;
    for (uint32_t i = 0; i < count; ++i) {
        if (!runs[i].blocks) continue;
        if (!native_ufs_store_read(runs[i].rel, runs[i].blocks, runs[i].dst)) return 0;
    }
    return 1;
}
