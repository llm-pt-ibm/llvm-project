# REQUIRES: ppc
# RUN: llvm-mc -filetype=obj -triple=powerpc64le %s -o %t.o
# RUN: ld.lld -shared %t.o -o %t.so
# RUN: llvm-objdump -d --no-show-raw-insn %t.so | FileCheck %s

## Test that PPC64 long branch thunks include std r2, 24(r1) to save the TOC
## pointer before branching, and that the post-call nop is patched to
## ld r2, 24(r1) when the callee has a global entry point (may clobber r2).
## This is needed for multi-TOC correctness: when a shared library's .text
## exceeds the 26-bit branch offset range, LLD creates long branch thunks
## that may redirect through different TOC groups.

.section .text.caller, "ax", @progbits
.globl caller
.type caller, @function
.p2align 4
caller:
  mflr 0
  std 0, 16(1)
  stdu 1, -32(1)
  bl callee
  nop
  addi 1, 1, 32
  ld 0, 16(1)
  mtlr 0
  blr
  .size caller, .-caller

## 32MB padding to force a long branch thunk.
.section .text.pad, "ax", @progbits
.space 0x2000000

.section .text.callee, "ax", @progbits
.globl callee
.type callee, @function
.p2align 4
callee:
  ## Global entry point: callee may clobber r2.
  addis 2, 12, .TOC.-callee@ha
  addi 2, 2, .TOC.-callee@l
  .localentry callee, .-callee
  li 3, 42
  blr
  .size callee, .-callee

## CHECK-LABEL: <__long_branch_callee>:
## CHECK-NEXT:    std 2, 24(1)
## CHECK-NEXT:    addis 12, 2,
## CHECK-NEXT:    ld 12,
## CHECK-NEXT:    mtctr 12
## CHECK-NEXT:    bctr

## CHECK-LABEL: <caller>:
## CHECK:         bl
## CHECK-NEXT:    ld 2, 24(1)
