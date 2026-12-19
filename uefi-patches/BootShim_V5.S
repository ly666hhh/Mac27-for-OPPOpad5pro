_Head:
  adr   x1, _Payload
  b     _Start

_StackBase:
  .quad 0xC6900000
_StackSize:
  .quad 0x02C00000
  .quad 0
  .quad 0
  .quad 0
  .quad 0
  .ascii "ARM\x64"
  .long 0

_Start:
  ldr   x9,  =0xFC800000
  ldr   x10, =0xFFFF0000
  ldr   x11, =0x459C00
  mov   x12, x10
1:
  stp   x10, x12, [x9], #16
  subs  x11, x11, #2
  b.ne  1b

  /* 1) Copy 3 MiB FD -> 0xC6900000 */
  mov   x4, x1
  ldr   x5, =0xC6900000
  ldr   x6, =0x00300000
_CopyFd:
  ldp   x2, x3, [x4], #16
  stp   x2, x3, [x5], #16
  subs  x6, x6, #16
  b.ne  _CopyFd

  /* 2) Copy UNXNFAT1 (40,121,792 B = 0x26435C0) -> 0xAF0000000 */
  ldr   x5, =0xAF0000000
  ldr   x6, =0x026435C0
_CopyPayload:
  ldp   x2, x3, [x4], #16
  stp   x2, x3, [x5], #16
  subs  x6, x6, #16
  b.ne  _CopyPayload

  dsb   sy
  mrs   x9, ctr_el0
  ubfx  x9, x9, #16, #4
  mov   x10, #4
  lsl   x9, x10, x9
  sub   x10, x9, #1

  ldr   x5, =0xC6900000
  bic   x8, x5, x10
  ldr   x7, =0x00300000
  add   x7, x5, x7
_CleanFd:
  dc    cvac, x8
  add   x8, x8, x9
  cmp   x8, x7
  b.lo  _CleanFd

  ldr   x11, =0xAF0000000
  bic   x8, x11, x10
  ldr   x7, =0x026435C0
  add   x7, x11, x7
_CleanPayload:
  dc    cvac, x8
  add   x8, x8, x9
  cmp   x8, x7
  b.lo  _CleanPayload

  dsb   sy
  ic    iallu
  dsb   sy
  isb
  br    x5

_Dead:
  b     _Dead

.text
.ltorg
.align 4

_Payload:
