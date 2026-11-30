# ==============================================================================
# RV32I Out-of-Order Processor Branch Verification Test Suite
# - No load instructions (no lb, lh, lw, lbu, lhu)
# - No infinite loops (all loops have strict finite bounds)
# - Tests taken/not-taken branches, signed/unsigned boundaries, RAW hazards
#   feeding branches, jal/jalr target & link behavior, and predictor patterns
#
# Convention:
#   t3 (x28) : Running signature / checksum (updated only on expected paths)
#   t4 (x29) : Expected / final signature snapshot
#   t5 (x30) : Status code (0 = running, 1 = PASS, 2 = FAIL)
#   t6 (x31) : Scratch / fault code
# ==============================================================================

.text
.section .text
.globl _start

_start:                                 # 0xaaaaa000
    addi    t3, zero, 0x100             # 0xaaaaa000
    addi    t4, zero, 0                 # 0xaaaaa004
    addi    t5, zero, 0                 # 0xaaaaa008
    addi    t6, zero, 0                 # 0xaaaaa00c

# ------------------------------------------------------------------------------
# Test 1: All 6 conditional branches (taken and not-taken) with RAW hazards
# ------------------------------------------------------------------------------
t1_cond_branches:                       # 0xaaaaa010
    addi    a0, zero, 15                # 0xaaaaa010
    addi    a1, zero, 15                # 0xaaaaa014
    sub     a2, a0, a1                  # 0xaaaaa018  # RAW hazard: a2 = 0 immediately before beq
    beq     a2, zero, t1_beq_taken      # 0xaaaaa01c
    addi    t6, zero, 101               # 0xaaaaa020
    jal     zero, test_fail             # 0xaaaaa024

t1_beq_taken:                           # 0xaaaaa028
    addi    t3, t3, 11                  # 0xaaaaa028

    # Not-taken beq
    addi    a3, a0, 1                   # 0xaaaaa02c  # a3 = 16
    beq     a0, a3, t1_bad_1            # 0xaaaaa030
    addi    t3, t3, 13                  # 0xaaaaa034
    jal     zero, t1_check_bne          # 0xaaaaa038

t1_bad_1:                               # 0xaaaaa03c
    addi    t6, zero, 102               # 0xaaaaa03c
    jal     zero, test_fail             # 0xaaaaa040

t1_check_bne:                           # 0xaaaaa044
    xor     a4, a0, a3                  # 0xaaaaa044  # a4 != 0
    bne     a4, zero, t1_bne_taken      # 0xaaaaa048
    addi    t6, zero, 103               # 0xaaaaa04c
    jal     zero, test_fail             # 0xaaaaa050

t1_bne_taken:                           # 0xaaaaa054
    addi    t3, t3, 17                  # 0xaaaaa054
    bne     a0, a1, t1_bad_2            # 0xaaaaa058
    addi    t3, t3, 19                  # 0xaaaaa05c
    jal     zero, t1_check_blt_bge      # 0xaaaaa060

t1_bad_2:                               # 0xaaaaa064
    addi    t6, zero, 104               # 0xaaaaa064
    jal     zero, test_fail             # 0xaaaaa068

t1_check_blt_bge:                       # 0xaaaaa06c
    addi    s0, zero, -20               # 0xaaaaa06c
    addi    s1, zero, 5                 # 0xaaaaa070
    add     s2, s0, s1                  # 0xaaaaa074  # RAW hazard: s2 = -15
    blt     s2, s1, t1_blt_taken        # 0xaaaaa078
    addi    t6, zero, 105               # 0xaaaaa07c
    jal     zero, test_fail             # 0xaaaaa080

t1_blt_taken:                           # 0xaaaaa084
    addi    t3, t3, 23                  # 0xaaaaa084
    bge     s1, s2, t1_bge_taken        # 0xaaaaa088
    addi    t6, zero, 106               # 0xaaaaa08c
    jal     zero, test_fail             # 0xaaaaa090

t1_bge_taken:                           # 0xaaaaa094
    addi    t3, t3, 29                  # 0xaaaaa094
    # Boundary equality on bge (s1 == s1)
    bge     s1, s1, t1_bge_eq           # 0xaaaaa098
    addi    t6, zero, 107               # 0xaaaaa09c
    jal     zero, test_fail             # 0xaaaaa0a0

t1_bge_eq:                              # 0xaaaaa0a4
    addi    t3, t3, 31                  # 0xaaaaa0a4
    # Not-taken blt (5 < -15 is false)
    blt     s1, s2, t1_bad_3            # 0xaaaaa0a8
    addi    t3, t3, 37                  # 0xaaaaa0ac
    jal     zero, t1_check_unsigned     # 0xaaaaa0b0

t1_bad_3:                               # 0xaaaaa0b4
    addi    t6, zero, 108               # 0xaaaaa0b4
    jal     zero, test_fail             # 0xaaaaa0b8

# ------------------------------------------------------------------------------
# Test 2: Signed vs. Unsigned boundaries (0x80000000, 0x7fffffff, 0xffffffff)
# ------------------------------------------------------------------------------
t1_check_unsigned:                      # 0xaaaaa0bc
    lui     s3, 0x80000                 # 0xaaaaa0bc  # s3 = 0x80000000 (-2147483648 signed, 2^31 unsigned)
    addi    s4, zero, 1                 # 0xaaaaa0c0  # s4 = 1

    # Signed: s3 < s4 is TRUE (-2^31 < 1)
    blt     s3, s4, t2_signed_ok        # 0xaaaaa0c4
    addi    t6, zero, 201               # 0xaaaaa0c8
    jal     zero, test_fail             # 0xaaaaa0cc

t2_signed_ok:                           # 0xaaaaa0d0
    addi    t3, t3, 41                  # 0xaaaaa0d0

    # Unsigned: s3 < s4 is FALSE (2^31 < 1 is false)
    bltu    s3, s4, t2_bad_unsigned_lt  # 0xaaaaa0d4
    bgeu    s3, s4, t2_unsigned_ge_ok   # 0xaaaaa0d8
    addi    t6, zero, 202               # 0xaaaaa0dc
    jal     zero, test_fail             # 0xaaaaa0e0

t2_bad_unsigned_lt:                     # 0xaaaaa0e4
    addi    t6, zero, 203               # 0xaaaaa0e4
    jal     zero, test_fail             # 0xaaaaa0e8

t2_unsigned_ge_ok:                      # 0xaaaaa0ec
    addi    t3, t3, 43                  # 0xaaaaa0ec

    # Max unsigned (0xffffffff) vs 0x7fffffff
    addi    s5, zero, -1                # 0xaaaaa0f0  # s5 = 0xffffffff
    lui     s6, 0x80000                 # 0xaaaaa0f4
    addi    s6, s6, -1                  # 0xaaaaa0f8  # s6 = 0x7fffffff

    # Signed: 0xffffffff (-1) < 0x7fffffff is TRUE
    blt     s5, s6, t2_max_signed_ok    # 0xaaaaa0fc
    addi    t6, zero, 204               # 0xaaaaa100
    jal     zero, test_fail             # 0xaaaaa104

t2_max_signed_ok:                       # 0xaaaaa108
    addi    t3, t3, 47                  # 0xaaaaa108

    # Unsigned: 0xffffffff > 0x7fffffff, so bltu must NOT be taken
    bltu    s5, s6, t2_bad_max_u        # 0xaaaaa10c
    bgeu    s5, s6, t2_max_unsigned_ok  # 0xaaaaa110
    addi    t6, zero, 205               # 0xaaaaa114
    jal     zero, test_fail             # 0xaaaaa118

t2_bad_max_u:                           # 0xaaaaa11c
    addi    t6, zero, 206               # 0xaaaaa11c
    jal     zero, test_fail             # 0xaaaaa120

t2_max_unsigned_ok:                     # 0xaaaaa124
    addi    t3, t3, 53                  # 0xaaaaa124

# ------------------------------------------------------------------------------
# Test 3: jal and jalr link registers, offsets, and LSB clearing on jalr
# ------------------------------------------------------------------------------
t3_jumps:                               # 0xaaaaa128
    jal     ra, t3_sub_add              # 0xaaaaa128
    # Expected return here after jal ra, t3_sub_add
    addi    a5, zero, 100               # 0xaaaaa12c
    bne     a0, a5, t3_bad_sub          # 0xaaaaa130
    addi    t3, t3, 59                  # 0xaaaaa134
    jal     zero, t3_jalr_test          # 0xaaaaa138

t3_sub_add:                             # 0xaaaaa13c
    addi    a0, zero, 75                # 0xaaaaa13c
    addi    a0, a0, 25                  # 0xaaaaa140
    jalr    zero, ra, 0                 # 0xaaaaa144

t3_bad_sub:                             # 0xaaaaa148
    addi    t6, zero, 301               # 0xaaaaa148
    jal     zero, test_fail             # 0xaaaaa14c

t3_jalr_test:                           # 0xaaaaa150
    # Compute target address of t3_jalr_landing (0xaaaaa170) and force bit 0 = 1
    # to verify that jalr clears bit 0 of (rs1 + imm) per RISC-V spec
    auipc   t0, 0                       # 0xaaaaa150
    addi    t0, t0, 32                  # 0xaaaaa154  # points past jalr block
    jal     t1, t3_get_exact_pc         # 0xaaaaa158

t3_get_exact_pc:                        # 0xaaaaa15c
    addi    t0, t1, 20                  # 0xaaaaa15c  # 0xaaaaa15c + 20 = 0xaaaaa170 (t3_jalr_landing)
    ori     t0, t0, 1                   # 0xaaaaa160  # set odd LSB to test hardware masking
    jalr    t2, t0, 0                   # 0xaaaaa164  # t2 gets 0xaaaaa168; jumps to 0xaaaaa170

    # Should never fall through here
    addi    t6, zero, 302               # 0xaaaaa168
    jal     zero, test_fail             # 0xaaaaa16c

t3_jalr_landing:                        # 0xaaaaa170
    addi    t3, t3, 61                  # 0xaaaaa170

    # Verify link register t2 (0xaaaaa168) points right after jalr instruction
    addi    t1, zero, 0                 # 0xaaaaa174
    jal     t1, t3_check_link_ref       # 0xaaaaa178

t3_check_link_ref:                      # 0xaaaaa17c
    # t1 is 0xaaaaa17c; return address of jalr was 0xaaaaa168 (t1 - 20)
    addi    t1, t1, -20                 # 0xaaaaa17c
    beq     t2, t1, t3_link_ok          # 0xaaaaa180
    addi    t6, zero, 303               # 0xaaaaa184
    jal     zero, test_fail             # 0xaaaaa188

t3_link_ok:                             # 0xaaaaa18c
    addi    t3, t3, 67                  # 0xaaaaa18c

# ------------------------------------------------------------------------------
# Test 4: Bounded loops & alternating predictor stress (strictly finite counts)
# ------------------------------------------------------------------------------
t4_bounded_loops:                       # 0xaaaaa190
    # Loop A: 32 iterations with alternating parity branch (0, 1, 0, 1, ...)
    addi    a0, zero, 0                 # 0xaaaaa190  # loop counter i = 0
    addi    a1, zero, 32                # 0xaaaaa194  # limit = 32
    addi    a2, zero, 0                 # 0xaaaaa198  # even count
    addi    a3, zero, 0                 # 0xaaaaa19c  # odd count

t4_loop_a:                              # 0xaaaaa1a0
    bge     a0, a1, t4_loop_a_done      # 0xaaaaa1a0
    andi    a4, a0, 1                   # 0xaaaaa1a4  # RAW hazard: parity of i
    bne     a4, zero, t4_odd_branch     # 0xaaaaa1a8
    addi    a2, a2, 1                   # 0xaaaaa1ac
    addi    t3, t3, 3                   # 0xaaaaa1b0
    jal     zero, t4_loop_a_step        # 0xaaaaa1b4

t4_odd_branch:                          # 0xaaaaa1b8
    addi    a3, a3, 1                   # 0xaaaaa1b8
    addi    t3, t3, 5                   # 0xaaaaa1bc

t4_loop_a_step:                         # 0xaaaaa1c0
    addi    a0, a0, 1                   # 0xaaaaa1c0
    jal     zero, t4_loop_a             # 0xaaaaa1c4

t4_loop_a_done:                         # 0xaaaaa1c8
    addi    a5, zero, 16                # 0xaaaaa1c8
    bne     a2, a5, t4_bad_loop_a       # 0xaaaaa1cc
    bne     a3, a5, t4_bad_loop_a       # 0xaaaaa1d0
    addi    t3, t3, 71                  # 0xaaaaa1d4
    jal     zero, t4_loop_b_init        # 0xaaaaa1d8

t4_bad_loop_a:                          # 0xaaaaa1dc
    addi    t6, zero, 401               # 0xaaaaa1dc
    jal     zero, test_fail             # 0xaaaaa1e0

t4_loop_b_init:                         # 0xaaaaa1e4
    # Loop B: 24 iterations with 3-cycle repeating pattern (mod 3 == 0)
    addi    a0, zero, 0                 # 0xaaaaa1e4
    addi    a1, zero, 24                # 0xaaaaa1e8
    addi    a2, zero, 0                 # 0xaaaaa1ec  # count where (i % 3) == 0
    addi    a4, zero, 0                 # 0xaaaaa1f0  # running mod-3 tracker

t4_loop_b:                              # 0xaaaaa1f4
    bge     a0, a1, t4_loop_b_done      # 0xaaaaa1f4
    beq     a4, zero, t4_mod3_zero      # 0xaaaaa1f8
    addi    a4, a4, 1                   # 0xaaaaa1fc
    jal     zero, t4_loop_b_next        # 0xaaaaa200

t4_mod3_zero:                           # 0xaaaaa204
    addi    a2, a2, 1                   # 0xaaaaa204
    addi    a4, zero, 1                 # 0xaaaaa208  # next state is 1
    addi    t3, t3, 7                   # 0xaaaaa20c

t4_loop_b_next:                         # 0xaaaaa210
    addi    a0, a0, 1                   # 0xaaaaa210
    jal     zero, t4_loop_b             # 0xaaaaa214

t4_loop_b_done:                         # 0xaaaaa218
    addi    a5, zero, 8                 # 0xaaaaa218
    bne     a2, a5, t4_bad_loop_b       # 0xaaaaa21c
    addi    t3, t3, 73                  # 0xaaaaa220
    jal     zero, t5_dependent_chains   # 0xaaaaa224

t4_bad_loop_b:                          # 0xaaaaa228
    addi    t6, zero, 402               # 0xaaaaa228
    jal     zero, test_fail             # 0xaaaaa22c

# ------------------------------------------------------------------------------
# Test 5: Back-to-back ALU-to-branch dependency chains (OoO squash stress)
# ------------------------------------------------------------------------------
t5_dependent_chains:                    # 0xaaaaa230
    addi    s0, zero, 10                # 0xaaaaa230
    addi    s1, zero, 20                # 0xaaaaa234
    addi    s2, zero, 30                # 0xaaaaa238

    # Chain 1: tight dependent arithmetic feeding blt / bgeu
    add     s0, s0, s1                  # 0xaaaaa23c  # s0 = 30
    sub     s1, s2, s0                  # 0xaaaaa240  # s1 = 0
    xori    s1, s1, 5                   # 0xaaaaa244  # s1 = 5
    slli    s1, s1, 2                   # 0xaaaaa248  # s1 = 20
    blt     s1, s0, t5_chain1_ok        # 0xaaaaa24c
    addi    t6, zero, 501               # 0xaaaaa250
    jal     zero, test_fail             # 0xaaaaa254

t5_chain1_ok:                           # 0xaaaaa258
    addi    t3, t3, 79                  # 0xaaaaa258

    # Chain 2: shift-right & logic feeding bne
    srli    s2, s0, 1                   # 0xaaaaa25c  # s2 = 15
    or      s2, s2, s1                  # 0xaaaaa260  # s2 = 31 (0x1f)
    andi    s2, s2, 31                  # 0xaaaaa264  # s2 = 31
    addi    s3, zero, 31                # 0xaaaaa268
    bne     s2, s3, t5_bad_chain2       # 0xaaaaa26c
    addi    t3, t3, 83                  # 0xaaaaa270
    jal     zero, test_pass             # 0xaaaaa274

t5_bad_chain2:                          # 0xaaaaa278
    addi    t6, zero, 502               # 0xaaaaa278
    jal     zero, test_fail             # 0xaaaaa27c

# ------------------------------------------------------------------------------
# Clean termination (no infinite loops, bounded instructions)
# ------------------------------------------------------------------------------
test_pass:                              # 0xaaaaa280
    addi    t4, t3, 0                   # 0xaaaaa280  # snapshot final signature in t4
    addi    t5, zero, 1                 # 0xaaaaa284  # status = PASS (1)
    jal     zero, test_halt             # 0xaaaaa288

test_fail:                              # 0xaaaaa28c
    addi    t4, t3, 0                   # 0xaaaaa28c  # snapshot signature at failure in t4
    addi    t5, zero, 2                 # 0xaaaaa290  # status = FAIL (2)

test_halt:
    slti x0, x0, -256