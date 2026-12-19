param(
  [Parameter(Mandatory=$true)][string]$ImagePath,
  [string]$Adb = "D:\Oppo Connect\daemon\bin\adb.exe"
)
$ErrorActionPreference = "Stop"

if (-not (Test-Path $ImagePath)) { throw "Image not found: $ImagePath" }
$devs = (& $Adb devices 2>&1) -join "`n"
if ($devs -notmatch "\tdevice") { throw "No ADB device connected" }

$slot = (& $Adb shell getprop ro.boot.slot_suffix 2>&1).Trim()
if ($slot -ne "_b") { throw "SAFETY ABORT: expected active Android on _b, got '$slot'" }

$tmp = Join-Path $env:TEMP "opd2511_gpt_tries1"
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

$AvbTail = "E:\hl\MyDocuments\deepseek-harness\default-workspace\opd2511-port\evidence\slot_a_rescue_backup\boot_a_avb_tail_8k.bin"
if (-not (Test-Path $AvbTail)) { throw "Relocated OEM AVB tail not found: $AvbTail" }
& $Adb push $ImagePath /data/local/tmp/boot_a_new.img
& $Adb push $AvbTail /data/local/tmp/avb_tail_8k.bin
$s1 = @'
set -e
IMG=/data/local/tmp/boot_a_new.img
TAIL=/data/local/tmp/avb_tail_8k.bin
SZ=$(wc -c < "$IMG")
blockdev --setrw /dev/block/by-name/boot_a 2>/dev/null || true
dd if="$IMG" of=/dev/block/by-name/boot_a bs=4096 conv=fsync 2>&1 | tail -n 2
# Write relocated 8 KiB OEM AVB0+AVBf chain footer at end of 96 MiB boot_a (supports images up to 95.9 MiB)
TOT_BA=$(($(blockdev --getsize64 /dev/block/by-name/boot_a) / 4096))
[ "$TOT_BA" = "24576" ]
dd if="$TAIL" of=/dev/block/by-name/boot_a bs=4096 seek=$((TOT_BA - 2)) count=2 conv=fsync 2>/dev/null
sync
H1=$(sha256sum "$IMG" | awk '{print $1}')
BLOCKS=$(( (SZ + 4095) / 4096 ))
H2=$(dd if=/dev/block/by-name/boot_a bs=4096 count="$BLOCKS" 2>/dev/null | head -c "$SZ" | sha256sum | awk '{print $1}')
echo "HASH_MATCH=$H1 vs $H2"
[ "$H1" = "$H2" ]
rm -f "$IMG" "$TAIL"
service call android.hardware.boot.IBootControl/default 9 i32 0
TOT=$(($(cat /sys/class/block/sde/size)/8))
dd if=/dev/block/sde of=/data/local/tmp/pri5.bin bs=4096 skip=1 count=5 2>/dev/null
dd if=/dev/block/sde of=/data/local/tmp/bak5.bin bs=4096 skip=$((TOT-5)) count=5 2>/dev/null
chmod 644 /data/local/tmp/pri5.bin /data/local/tmp/bak5.bin
exit
'@ -replace "`r`n", "`n"
$s1 | & $Adb shell "su"
if ($LASTEXITCODE -ne 0) { throw "Failed writing boot_a or setting active slot A" }

& $Adb pull /data/local/tmp/pri5.bin "$tmp\pri5.bin"
& $Adb pull /data/local/tmp/bak5.bin "$tmp\bak5.bin"

python -c "
import struct, zlib
from pathlib import Path
tmp = Path(r'$tmp')
pri = bytearray((tmp / 'pri5.bin').read_bytes())
bak = bytearray((tmp / 'bak5.bin').read_bytes())
def check_gpt(hdr, entries, label):
    sig, rev, hsz, hcrc, res, cur, alt, first_u, last_u, guid, part_lba, num_e, esz, ecrc = struct.unpack_from('<8sIIIIQQQQ16sQIII', hdr, 0)
    assert sig == b'EFI PART' and num_e == 128 and esz == 128
    assert hcrc == (zlib.crc32(hdr[:16] + b'\x00\x00\x00\x00' + hdr[20:hsz]) & 0xffffffff), f'{label} hcrc'
    assert ecrc == (zlib.crc32(entries[:128*128]) & 0xffffffff), f'{label} ecrc'
    return hsz
pri_hdr, pri_ent = pri[0:4096], pri[4096:20480]
bak_ent, bak_hdr = bak[0:16384], bak[16384:20480]
hp = check_gpt(pri_hdr, pri_ent, 'PRE_PRI')
hb = check_gpt(bak_hdr, bak_ent, 'PRE_BAK')
for lbl, ent in (('PRI', pri_ent), ('BAK', bak_ent)):
    assert ent[11*128+56:11*128+128].decode('utf-16le').rstrip('\x00') == 'boot_a', lbl
    assert ent[55*128+56:55*128+128].decode('utf-16le').rstrip('\x00') == 'boot_b', lbl
    assert ent[11*128+54] == 0x3f, f'{lbl} unexpected boot_a 0x{ent[11*128+54]:02x}'
    assert (ent[55*128+54] & 0x40) == 0x40, f'{lbl} boot_b not successful 0x{ent[55*128+54]:02x}'
pri_ent[11*128+54] = 0x0f
bak_ent[11*128+54] = 0x0f
for hdr, ent, hsz in ((pri_hdr, pri_ent, hp), (bak_hdr, bak_ent, hb)):
    struct.pack_into('<I', hdr, 88, zlib.crc32(ent[:128*128]) & 0xffffffff)
    struct.pack_into('<I', hdr, 16, 0)
    struct.pack_into('<I', hdr, 16, zlib.crc32(hdr[:hsz]) & 0xffffffff)
check_gpt(pri_hdr, pri_ent, 'POST_PRI')
check_gpt(bak_hdr, bak_ent, 'POST_BAK')
(tmp / 'pri5_new.bin').write_bytes(bytes(pri_hdr) + bytes(pri_ent))
(tmp / 'bak5_new.bin').write_bytes(bytes(bak_ent) + bytes(bak_hdr))
print('GPT_TRIES_1_OK')
"
if ($LASTEXITCODE -ne 0) { throw "GPT CRC32 verify/patch failed" }

& $Adb push "$tmp\pri5_new.bin" /data/local/tmp/pri5_new.bin
& $Adb push "$tmp\bak5_new.bin" /data/local/tmp/bak5_new.bin
$s2 = @'
set -e
TOT=$(($(cat /sys/class/block/sde/size)/8))
dd if=/data/local/tmp/pri5_new.bin of=/dev/block/sde bs=4096 seek=1 count=5 conv=fsync 2>/dev/null
dd if=/data/local/tmp/bak5_new.bin of=/dev/block/sde bs=4096 seek=$((TOT-5)) count=5 conv=fsync 2>/dev/null
sync
rm -f /data/local/tmp/pri5*.bin /data/local/tmp/bak5*.bin
exit
'@ -replace "`r`n", "`n"
$s2 | & $adb shell "su"
if ($LASTEXITCODE -ne 0) { throw "Failed writing patched GPT" }

& $Adb reboot
Write-Host "Flashed boot_a with tries=1 and rebooted cleanly."
