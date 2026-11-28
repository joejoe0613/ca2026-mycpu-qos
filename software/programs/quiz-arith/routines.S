// SPDX-License-Identifier: MIT
// quiz-arith: write the routines of Problem C of the quiz here, in RV32I
// assembly. The contracts are in quiz-arith.h; the checks in main.c say what each
// routine must compute, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); a0 and a1 carry the arguments and the results; s0 to s11 and sp
// must come back as they were; a routine may call another one of this file.
// Every routine below returns zeros, so every check fails until you replace it.

    .text

    .globl quiz_mulu
    .type quiz_mulu, @function
quiz_mulu:                      # a0 = a * b modulo 2^32, a = a0, b = a1
    bgeu    a0, a1, 1f          # make a1 the smaller operand -> fewer loop trips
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
9:  mv      a0, t0
    ret
    .size quiz_mulu, .-quiz_mulu

    .globl quiz_qmul15
    .type quiz_qmul15, @function
quiz_qmul15:                    # a0 = a * b in Q15, rounded, a tie away from zero
    addi    sp, sp, -16         # (a, b are 16-bit Q15 values: |a*b| <= 2^30)
    sw      ra, 12(sp)
    and     t0, a0, a1
    bgez    t0, 1f              # both negative -> negate both, so mulu's
    neg     a0, a0              # "smaller operand" is a small positive number
    neg     a1, a1
1:  jal     ra, quiz_mulu       # a0 = exact signed product p (mod 2^32)
    srai    t0, a0, 31          # -1 if p < 0
    lui     t1, 4               # 2^14
    add     a0, a0, t1
    add     a0, a0, t0          # bias 2^14 (or 2^14 - 1 if p < 0): ties go away from 0
    srai    a0, a0, 15
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret
    .size quiz_qmul15, .-quiz_qmul15

    .globl quiz_udivmod
    .type quiz_udivmod, @function
quiz_udivmod:                   # a0 = n / d, a1 = n % d (unsigned, d != 0)
    bltu    a0, a1, 7f          # n < d: q = 0, r = n
    li      t0, 1               # quotient bit
    bltz    a1, 2f
    bgeu    a1, a0, 2f
1:  slli    a1, a1, 1           # align d under the top of n (skips leading zeros)
    slli    t0, t0, 1
    bltz    a1, 2f
    bltu    a1, a0, 1b
2:  li      t1, 0
3:  bltu    a0, a1, 4f
    sub     a0, a0, a1
    or      t1, t1, t0
4:  srli    a1, a1, 1
    srli    t0, t0, 1
    bnez    t0, 3b
    mv      a1, a0
    mv      a0, t1
    ret
7:  mv      a1, a0
    li      a0, 0
    ret
    .size quiz_udivmod, .-quiz_udivmod

    .globl quiz_isqrt
    .type quiz_isqrt, @function
quiz_isqrt:                     # a0 = floor(sqrt(x)), a1 = x - a0 * a0
    li      t0, 0               # result
    lui     t1, 0x40000         # bit = 1 << 30
1:  bleu    t1, a0, 2f          # find the highest power of 4 <= x
    srli    t1, t1, 2
    bnez    t1, 1b
2:  beqz    t1, 4f
    add     t2, t0, t1
    srli    t0, t0, 1
    bltu    a0, t2, 3f
    sub     a0, a0, t2          # x -= res + bit
    add     t0, t0, t1          # res = (res >> 1) + bit
3:  srli    t1, t1, 2
    j       2b
4:  mv      a1, a0              # what is left of x is x - res^2
    mv      a0, t0
    ret
    .size quiz_isqrt, .-quiz_isqrt

    .globl quiz_smin
    .type quiz_smin, @function
quiz_smin:                      # a0 = the smaller of a0 and a1 (signed)
    blt     a0, a1, 1f
    mv      a0, a1
1:  ret
    .size quiz_smin, .-quiz_smin

    .globl quiz_clz5
    .type quiz_clz5, @function
quiz_clz5:                      # a0 = the leading zeros of a0 (a0 != 0)
    li      t0, 0
    srli    t1, a0, 16
    bnez    t1, 1f
    addi    t0, t0, 16
    slli    a0, a0, 16
1:  srli    t1, a0, 24
    bnez    t1, 2f
    addi    t0, t0, 8
    slli    a0, a0, 8
2:  srli    t1, a0, 28
    bnez    t1, 3f
    addi    t0, t0, 4
    slli    a0, a0, 4
3:  srli    t1, a0, 30
    bnez    t1, 4f
    addi    t0, t0, 2
    slli    a0, a0, 2
4:  srli    t1, a0, 31
    bnez    t1, 5f
    addi    t0, t0, 1
5:  mv      a0, t0
    ret
    .size quiz_clz5, .-quiz_clz5
