#!/bin/bash
set -euo pipefail
real="/opt/unixnu-linux/XcodeDefault.xctoolchain/usr/bin/iig"
"$real" "$@"
impl=""
prev=""
for a in "$@"; do
  case "$a" in
    --impl=*) impl="${a#--impl=}" ;;
    *) if [ "$prev" = "--impl" ]; then impl="$a"; fi ;;
  esac
  prev="$a"
done
if [ -n "$impl" ] && [ -f "$impl" ]; then
  python3 - "$impl" << 'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text()
old = "#define SimpleMemberFunctionCast(cfnty, self, func) ({ union { typeof(func) memfun; cfnty cfun; } pair; pair.memfun = func; pair.cfun; })"
new = """#if __has_feature(ptrauth_calls)
#include <ptrauth.h>
#define SimpleMemberFunctionCast(cfnty, self, func) ({ \\
    union { typeof(func) memfun; void *raw; } _smfc_in; \\
    _smfc_in.memfun = (func); \\
    union { void *raw; cfnty cfun; } _smfc_out; \\
    _smfc_out.raw = _smfc_in.raw ? ptrauth_auth_and_resign( \\
        _smfc_in.raw, \\
        ptrauth_key_function_pointer, ptrauth_type_discriminator(typeof(func)), \\
        ptrauth_key_function_pointer, ptrauth_type_discriminator(cfnty)) : nullptr; \\
    _smfc_out.cfun; \\
})
#else
#define SimpleMemberFunctionCast(cfnty, self, func) ({ union { typeof(func) memfun; cfnty cfun; } pair; pair.memfun = func; pair.cfun; })
#endif"""
if old in s and "ptrauth_auth_and_resign" not in s:
    p.write_text(s.replace(old, new, 1))
PY
fi
