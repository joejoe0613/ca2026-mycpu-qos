// SPDX-License-Identifier: MIT
// quiz-nn: write the routines of Problem E of the quiz here, in RV32I assembly.
// The contracts are in quiz-nn.h; the checks in main.c say what each routine
// must compute, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); a0 and a1 carry the arguments and the results; s0 to s11 and sp
// must come back as they were; a routine may call another one of this file.
// quiz_states (the array of states) is defined by main.c: use
// lui/addi with %hi(quiz_states) and %lo(quiz_states). The tables of the network
// come in through the pointer in a1 of quiz_net.
// Every routine below returns zeros, so every check fails until you replace it.


    .text

    .globl quiz_rank
    .type quiz_rank, @function
quiz_rank:                      # a0 = p * 1197 + o, p = a0, o = a1
    slli    t0, a0, 3           # 1197 = 9 * 133 = 9 * (128 + 4 + 1)
    add     a0, a0, t0          # 9p
    slli    t0, a0, 2
    add     t0, t0, a0          # 5 * 9p
    slli    a0, a0, 7
    add     a0, a0, t0          # 133 * 9p
    add     a0, a0, a1
    ret
    .size quiz_rank, .-quiz_rank

    .globl quiz_slot
    .type quiz_slot, @function
quiz_slot:                      # a0 = quiz_states + 130 * i, i = a0
    slli    t0, a0, 6
    add     a0, a0, t0          # 65 * i
    slli    a0, a0, 1           # 130 * i
    lui     t0, %hi(quiz_states)
    add     a0, a0, t0
    addi    a0, a0, %lo(quiz_states)
    ret
    .size quiz_slot, .-quiz_slot

    .globl quiz_state_copy
    .type quiz_state_copy, @function
quiz_state_copy:                # element dst = element src, dst = a0, src = a1 (even)
    beq     a0, a1, 9f          # same element: nothing to copy
    slli    t0, a0, 7           # dst * 130 = dst * 128 + dst * 2
    slli    t1, a0, 1
    add     a0, t0, t1
    slli    t0, a1, 7           # src * 130
    slli    t1, a1, 1
    add     a1, t0, t1
    lui     t2, %hi(quiz_states)
    addi    t2, t2, %lo(quiz_states)
    add     a0, a0, t2          # a0 = &element dst
    add     a1, a1, t2          # a1 = &element src
    lw      t0, 0(a1)
    lw      t1, 4(a1)
    lw      t2, 8(a1)
    lw      t3, 12(a1)
    sw      t0, 0(a0)
    sw      t1, 4(a0)
    sw      t2, 8(a0)
    sw      t3, 12(a0)
    lw      t0, 16(a1)
    lw      t1, 20(a1)
    lw      t2, 24(a1)
    lw      t3, 28(a1)
    sw      t0, 16(a0)
    sw      t1, 20(a0)
    sw      t2, 24(a0)
    sw      t3, 28(a0)
    lw      t0, 32(a1)
    lw      t1, 36(a1)
    lw      t2, 40(a1)
    lw      t3, 44(a1)
    sw      t0, 32(a0)
    sw      t1, 36(a0)
    sw      t2, 40(a0)
    sw      t3, 44(a0)
    lw      t0, 48(a1)
    lw      t1, 52(a1)
    lw      t2, 56(a1)
    lw      t3, 60(a1)
    sw      t0, 48(a0)
    sw      t1, 52(a0)
    sw      t2, 56(a0)
    sw      t3, 60(a0)
    lw      t0, 64(a1)
    lw      t1, 68(a1)
    lw      t2, 72(a1)
    lw      t3, 76(a1)
    sw      t0, 64(a0)
    sw      t1, 68(a0)
    sw      t2, 72(a0)
    sw      t3, 76(a0)
    lw      t0, 80(a1)
    lw      t1, 84(a1)
    lw      t2, 88(a1)
    lw      t3, 92(a1)
    sw      t0, 80(a0)
    sw      t1, 84(a0)
    sw      t2, 88(a0)
    sw      t3, 92(a0)
    lw      t0, 96(a1)
    lw      t1, 100(a1)
    lw      t2, 104(a1)
    lw      t3, 108(a1)
    sw      t0, 96(a0)
    sw      t1, 100(a0)
    sw      t2, 104(a0)
    sw      t3, 108(a0)
    lw      t0, 112(a1)
    lw      t1, 116(a1)
    lw      t2, 120(a1)
    lw      t3, 124(a1)
    lhu     t4, 128(a1)
    sw      t0, 112(a0)
    sw      t1, 116(a0)
    sw      t2, 120(a0)
    sw      t3, 124(a0)
    sh      t4, 128(a0)
9:  ret
    .size quiz_state_copy, .-quiz_state_copy

    .globl quiz_mul16
    .type quiz_mul16, @function
quiz_mul16:                     # a0 = a * b, a = a0, b = a1 from -4096 to 4096
    bgez    a1, 1f              # make the multiplier non-negative: (-a) * (-b)
    neg     a0, a0
    neg     a1, a1
1:  li      t0, 0
    beqz    a1, 9f
2:  andi    t1, a1, 1           # 4 multiplier bits per trip (b <= 4096: at most 4 trips)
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
    .size quiz_mul16, .-quiz_mul16

    .globl quiz_net
    .type quiz_net, @function
quiz_net:                       # a0 = the sine of u in Q4.12, u = a0, tables at a1
    lh      a3, 48(a1)          # acc = B2 << 12
    slli    a3, a3, 12
    addi    a4, a1, 50          # a4 = &TAB[0]
    addi    a2, a1, 16          # a2 = end of W (loop bound for the pointer a1)
    lui     a5, 4               # a5 = 16384
    li      a6, 32767           # a6 = clamp top
.Lnet_j:
    lh      t0, 0(a1)           # W[j]
    mv      t1, a0              # multiplier = u (>= 0)
    li      t2, 0
    beqz    t1, .Ln1_end
.Ln1_top:
    andi    t3, t1, 1
    beqz    t3, .Ln1_b0
    add     t2, t2, t0
.Ln1_b0:
    andi    t3, t1, 2
    beqz    t3, .Ln1_b1
    slli    t4, t0, 1
    add     t2, t2, t4
.Ln1_b1:
    andi    t3, t1, 4
    beqz    t3, .Ln1_b2
    slli    t4, t0, 2
    add     t2, t2, t4
.Ln1_b2:
    andi    t3, t1, 8
    beqz    t3, .Ln1_b3
    slli    t4, t0, 3
    add     t2, t2, t4
.Ln1_b3:
    srli    t1, t1, 4
    slli    t0, t0, 4
    bnez    t1, .Ln1_top
.Ln1_end:
    srai    t2, t2, 12          # (W[j] * u) >> 12
    lh      t0, 16(a1)          # B[j]
    add     t2, t2, t0
    add     t2, t2, a5          # t = z + 16384
    bgeu    a6, t2, .Lnet_in    # 0 <= t <= 32767 (unsigned compare also catches t < 0)
    srai    t3, t2, 31          # out of range: t < 0 -> 0, t > 32767 -> 32767
    not     t3, t3
    and     t2, t3, a6
.Lnet_in:
    srli    t3, t2, 10          # i
    andi    t2, t2, 1023        # f (multiplier >= 0)
    slli    t3, t3, 1
    add     t3, t3, a4          # &TAB[i]
    lh      t4, 0(t3)           # TAB[i]
    lh      t5, 2(t3)           # TAB[i+1]
    sub     t5, t5, t4          # difference
    li      t6, 0
    beqz    t2, .Ln2_end
.Ln2_top:
    andi    t0, t2, 1
    beqz    t0, .Ln2_b0
    add     t6, t6, t5
.Ln2_b0:
    andi    t0, t2, 2
    beqz    t0, .Ln2_b1
    slli    t3, t5, 1
    add     t6, t6, t3
.Ln2_b1:
    andi    t0, t2, 4
    beqz    t0, .Ln2_b2
    slli    t3, t5, 2
    add     t6, t6, t3
.Ln2_b2:
    andi    t0, t2, 8
    beqz    t0, .Ln2_b3
    slli    t3, t5, 3
    add     t6, t6, t3
.Ln2_b3:
    srli    t2, t2, 4
    slli    t5, t5, 4
    bnez    t2, .Ln2_top
.Ln2_end:
    srai    t6, t6, 10
    add     t4, t4, t6          # act(z)
    lh      t5, 32(a1)          # V[j]
    bgez    t4, .Lnet_pos       # make the multiplier non-negative: (-v) * (-act)
    neg     t4, t4
    neg     t5, t5
.Lnet_pos:
    li      t6, 0
    beqz    t4, .Ln3_end
.Ln3_top:
    andi    t0, t4, 1
    beqz    t0, .Ln3_b0
    add     t6, t6, t5
.Ln3_b0:
    andi    t0, t4, 2
    beqz    t0, .Ln3_b1
    slli    t3, t5, 1
    add     t6, t6, t3
.Ln3_b1:
    andi    t0, t4, 4
    beqz    t0, .Ln3_b2
    slli    t3, t5, 2
    add     t6, t6, t3
.Ln3_b2:
    andi    t0, t4, 8
    beqz    t0, .Ln3_b3
    slli    t3, t5, 3
    add     t6, t6, t3
.Ln3_b3:
    srli    t4, t4, 4
    slli    t5, t5, 4
    bnez    t4, .Ln3_top
.Ln3_end:
    add     a3, a3, t6
    addi    a1, a1, 2
    bne     a1, a2, .Lnet_j
    srai    a0, a3, 12
    ret
    .size quiz_net, .-quiz_net


    .globl quiz_dfs
    .type quiz_dfs, @function
quiz_dfs:                       # a0 = sum over m = n..0 of (x ^ m), n = a0, x = a1
    beqz    a0, 1f              # dfs(0, x) = x
    addi    sp, sp, -16         # one 16-byte frame per level
    sw      ra, 12(sp)
    sw      a0, 8(sp)           # n
    sw      a1, 0(sp)           # x
    addi    a0, a0, -1
    jal     ra, quiz_dfs        # dfs(n - 1, x)
    lw      t0, 8(sp)
    lw      t1, 0(sp)
    xor     t0, t0, t1
    add     a0, a0, t0          # + (x ^ n)
    lw      ra, 12(sp)
    addi    sp, sp, 16
    ret
1:  mv      a0, a1
    ret
    .size quiz_dfs, .-quiz_dfs
