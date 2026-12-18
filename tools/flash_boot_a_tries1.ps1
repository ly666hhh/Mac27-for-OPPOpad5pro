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

& $Adb push $ImagePath /data/local/tmp/boot_a_new.img
$s1 = @'
set -e
IMG=/data/local/tmp/boot_a_new.img
SZ=$(wc -c < "$IMG")
dd if="$IMG" of=/dev/block/by-name/boot_a bs=4096 conv=fsync 2>&1 | tail -n 2
sync
H1=$(sha256sum "$IMG" | awk '{print $1}')
H2=$(dd if=/dev/block/by-name/boot_a bs=1 count="$SZ" 2>/dev/null | sha256sum | awk '{print $1}')
echo "HASH_MATCH=$H1 vs $H2"
[ "$H1" = "$H2" ]
rm -f "$IMG"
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
assert pri_ent == bak_ent
off = 11 * 128
assert pri_ent[off+56:off+128].decode('utf-16le').rstrip('\x00') == 'boot_a'
assert pri_ent[off+54] == 0x3f, f'unexpected 0x{pri_ent[off+54]:02x}'
pri_ent[off+54] = 0x0f
bak_ent[off+54] = 0x0f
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
