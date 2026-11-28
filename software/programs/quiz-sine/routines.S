// SPDX-License-Identifier: MIT
// quiz-sine: write the routines of Problem D of the quiz here, in RV32I
// assembly. The contracts are in quiz-sine.h; the checks in main.c say what each
// routine must compute, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); a0 and a1 carry the arguments and the results; s0 to s11 and sp
// must come back as they were; a routine may call another one of this file.
// The harness gives no table: the coefficients A, B and C of quiz_sinq are yours
// to derive and to place (quiz-sine.h says how), and so is Q = 1024.
// Every routine below returns zeros, so every check fails until you replace it.

    .text

    .globl quiz_f32_to_bf16
    .type quiz_f32_to_bf16, @function
quiz_f32_to_bf16:               # a0 = the BF16 pattern of the binary32 pattern a0 (no NaN)
    srli    t0, a0, 16
    andi    t0, t0, 1           # lowest bit of the part that is kept
    li      t1, 0x7FFF
    add     a0, a0, t1          # + 0x7FFF + lsb: round to nearest, tie to even
    add     a0, a0, t0
    srli    a0, a0, 16          # drop the low half
    ret
    .size quiz_f32_to_bf16, .-quiz_f32_to_bf16

    .globl quiz_fold
    .type quiz_fold, @function
quiz_fold:                      # a0 = r (0 to Q), a1 = 1 when the sine of the angle a0 is negative
    srli    a1, a0, 11
    andi    a1, a1, 1           # neg = the half turn bit
    andi    a0, a0, 0x7FF       # p = angle mod 2Q
    addi    t0, a0, -1025
    bltz    t0, 1f              # p <= Q: r = p
    li      t1, 2048
    sub     a0, t1, a0          # else r = 2Q - p
1:  ret
    .size quiz_fold, .-quiz_fold

    .globl quiz_mulq15
    .type quiz_mulq15, @function
quiz_mulq15:                    # a0 = (a0 * a1) >> 15, unsigned, the product below 2^32
    bgeu    a0, a1, 1f          # make a1 the smaller operand: fewer loop trips
    mv      t0, a0
    mv      a0, a1
    mv      a1, t0
1:  li      t0, 0
    beqz    a1, 9f
2:  andi    t1, a1, 1           # 4 multiplier bits per trip
    beqz    t1, 3f
    add     t0, t0, a0
3:  andi    t1, a1, 2
    beqz    t1, 4f
    slli    t2, a0, 1
    add     t0, t0, t2
4:  andi    t1, a1, 4
    beqz    t1, 5f
    slli    t2, a0, 2
    add     t0, t0, t2
5:  andi    t1, a1, 8
    beqz    t1, 6f
    slli    t2, a0, 3
    add     t0, t0, t2
6:  srli    a1, a1, 4
    slli    a0, a0, 4
    bnez    a1, 2b
9:  srli    a0, t0, 15          # floor(product / 2^15)
    ret                         # (clobbers only t0-t2, a0, a1: sinq relies on it)
    .size quiz_mulq15, .-quiz_mulq15

    .globl quiz_sinq
    .type quiz_sinq, @function
quiz_sinq:                      # a0 = P(x / Q) in Q15, x = a0 from 0 to Q
    addi    sp, sp, -16
    sw      ra, 12(sp)
    slli    a2, a0, 5           # u = x << 5, kept in a2 across the calls
    mv      a0, a2
    mv      a1, a2
    jal     ra, quiz_mulq15     # u2 = (u * u) >> 15
    mv      a3, a0              # u2, kept in a3
    slli    t0, a3, 3           # C * u2 with C = 2269 = 4 * 7 * 9 * 9 + 1
    sub     t0, t0, a3          # 7 u2
    slli    t1, t0, 3
    add     t0, t0, t1          # 63 u2
    slli    t1, t0, 3
    add     t0, t0, t1          # 567 u2
    slli    t0, t0, 2           # 2268 u2
    add     t0, t0, a3          # 2269 u2
    srli    t0, t0, 15
    li      t1, 20922           # B
    sub     a1, t1, t0          # t = B - ((C * u2) >> 15)
    mv      a0, a3
    jal     ra, quiz_mulq15     # (u2 * t) >> 15
    li      t1, 51421           # A
    sub     a1, t1, a0          # t = A - ((u2 * t) >> 15)
    mv      a0, a2
    jal     ra, quiz_mulq15     # p = (u * t) >> 15
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret
    .size quiz_sinq, .-quiz_sinq
