// SPDX-License-Identifier: MIT
// quiz-enc: write the instruction builders of Problem A of the quiz here, in RV32I
// assembly. The contracts are in quiz-enc.h; the checks in main.c say what each
// routine must return, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); the arguments are in a0, a1, ... and the word comes back in a0; s0 to
// s11 and sp must come back as they were; a routine may call another one of this file.
// Every routine below returns zero, so every check fails until you replace it.

    .text

    .globl quiz_mk_i
    .type quiz_mk_i, @function
quiz_mk_i:                      # a0 = opcode, a1 = funct3, a2 = rd, a3 = rs1, a4 = imm (12 bits)
    slli    a1, a1, 12
    or      a0, a0, a1
    slli    a2, a2, 7
    or      a0, a0, a2
    slli    a3, a3, 15
    or      a0, a0, a3
    slli    a4, a4, 20          # imm[11:0] -> [31:20], bits above 11 fall off
    or      a0, a0, a4
    ret
    .size quiz_mk_i, .-quiz_mk_i

    .globl quiz_mk_s
    .type quiz_mk_s, @function
quiz_mk_s:                      # a0 = funct3, a1 = rs1, a2 = rs2, a3 = imm (-2048 to 2047)
    slli    a0, a0, 12
    ori     a0, a0, 0x23        # opcode STORE
    slli    a1, a1, 15
    or      a0, a0, a1
    slli    a2, a2, 20
    or      a0, a0, a2
    slli    a1, a3, 27          # imm[4:0] -> [31:27] ...
    srli    a1, a1, 20          # ... -> [11:7]
    or      a0, a0, a1
    srli    a3, a3, 5           # imm[11:5] -> [31:25] (higher bits fall off)
    slli    a3, a3, 25
    or      a0, a0, a3
    ret
    .size quiz_mk_s, .-quiz_mk_s

    .globl quiz_mk_b
    .type quiz_mk_b, @function
quiz_mk_b:                      # a0 = funct3, a1 = rs1, a2 = rs2, a3 = off (even, -4096 to 4094)
    slli    a0, a0, 12
    ori     a0, a0, 0x63        # opcode BRANCH
    slli    a1, a1, 15
    or      a0, a0, a1
    slli    a2, a2, 20
    or      a0, a0, a2
    srli    t0, a3, 12          # off[12] -> [31]
    slli    t0, t0, 31
    or      a0, a0, t0
    andi    t0, a3, 0x7E0       # off[10:5] -> [30:25]
    slli    t0, t0, 20
    or      a0, a0, t0
    andi    t0, a3, 0x1E        # off[4:1] -> [11:8]
    slli    t0, t0, 7
    or      a0, a0, t0
    srli    t0, a3, 4           # off[11] -> [7]
    andi    t0, t0, 0x80
    or      a0, a0, t0
    ret
    .size quiz_mk_b, .-quiz_mk_b

    .globl quiz_mk_j
    .type quiz_mk_j, @function
quiz_mk_j:                      # a0 = rd, a1 = off (even, -1048576 to 1048574)
    slli    a0, a0, 7
    ori     a0, a0, 0x6F        # opcode JAL
    srli    t0, a1, 20          # off[20] -> [31]
    slli    t0, t0, 31
    or      a0, a0, t0
    andi    t0, a1, 0x7FE       # off[10:1] -> [30:21]
    srli    t1, a1, 11
    andi    t1, t1, 1           # off[11] -> [20]  (joins the field below)
    or      t0, t0, t1
    slli    t0, t0, 20
    or      a0, a0, t0
    lui     t0, 0xFF            # mask 0xFF000: off[19:12] stays in place
    and     t0, t0, a1
    or      a0, a0, t0
    ret
    .size quiz_mk_j, .-quiz_mk_j

    .globl quiz_mk_u
    .type quiz_mk_u, @function
quiz_mk_u:                      # a0 = opcode (lui 0x37, auipc 0x17), a1 = rd, a2 = imm20
    slli    a1, a1, 7
    or      a0, a0, a1
    slli    a2, a2, 12          # imm20 -> [31:12]
    or      a0, a0, a2
    ret
    .size quiz_mk_u, .-quiz_mk_u
