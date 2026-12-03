cp3_loadstore.s:
.option norvc
.option norelax
.section .text
.align 4
.globl _start

_start:                                     # 0xaaaaa000
    addi    x28, x0, 0x100                  # 0xaaaaa000
    addi    x29, x0, 0                      # 0xaaaaa004
    addi    x30, x0, 0                      # 0xaaaaa008
    addi    x31, x0, 0                      # 0xaaaaa00c
    lui     x23, %hi(_data)                 # 0xaaaaa010  # load upper 20 bits of _data
    addi    x23, x23, %lo(_data)            # 0xaaaaa014  # x23 = &_data

# ------------------------------------------------------------------------------
# Test 1: Basic sw/lw and sub-word sign/zero extension (lb, lbu, lh, lhu)
# ------------------------------------------------------------------------------
t1_sw_lw_basic:                             # 0xaaaaa018
    addi    x10, x0, 0x123                  # 0xaaaaa018
    slli    x10, x10, 4                     # 0xaaaaa01c  # x10 = 0x1230
    addi    x10, x10, 0x45                  # 0xaaaaa020  # x10 = 0x1275
    sw      x10, 0(x23)                     # 0xaaaaa024
    lw      x11, 0(x23)                     # 0xaaaaa028
    bne     x10, x11, t1_bad_1              # 0xaaaaa02c
    addi    x28, x28, 11                    # 0xaaaaa030
    jal     x0, t1_subword_setup            # 0xaaaaa034

t1_bad_1:                                   # 0xaaaaa038
    addi    x31, x0, 101                    # 0xaaaaa038
    jal     x0, test_fail                   # 0xaaaaa03c

t1_subword_setup:                           # 0xaaaaa040
    lui     x12, 0x12345                    # 0xaaaaa040  # x12 = 0x12345000
    addi    x12, x12, -0x78                 # 0xaaaaa044  # x12 = 0x12344f88 (byte0=0x88, half0=0x4f88)
    sw      x12, 4(x23)                     # 0xaaaaa048
    lb      x13, 4(x23)                     # 0xaaaaa04c  # expect -120 (0xffffff88)
    lbu     x14, 4(x23)                     # 0xaaaaa050  # expect 136  (0x00000088)
    lh      x15, 4(x23)                     # 0xaaaaa054  # expect 20360 (0x00004f88)
    lhu     x16, 4(x23)                     # 0xaaaaa058  # expect 20360 (0x00004f88)
    addi    x17, x0, -120                   # 0xaaaaa05c
    bne     x13, x17, t1_bad_2              # 0xaaaaa060
    addi    x17, x0, 136                    # 0xaaaaa064
    bne     x14, x17, t1_bad_2              # 0xaaaaa068
    lui     x17, 5                          # 0xaaaaa06c  # 0x5000
    addi    x17, x17, -120                  # 0xaaaaa070  # 0x5000 - 120 = 0x4f88 (20360)
    bne     x15, x17, t1_bad_2              # 0xaaaaa074
    bne     x16, x17, t1_bad_2              # 0xaaaaa078
    addi    x28, x28, 13                    # 0xaaaaa07c
    jal     x0, t2_forwarding               # 0xaaaaa080

t1_bad_2:                                   # 0xaaaaa084
    addi    x31, x0, 102                    # 0xaaaaa084
    jal     x0, test_fail                   # 0xaaaaa088

# ------------------------------------------------------------------------------
# Test 2: Store-to-load forwarding & partial byte/halfword overwrites
# ------------------------------------------------------------------------------
t2_forwarding:                              # 0xaaaaa08c
    addi    x10, x0, 0x5a                   # 0xaaaaa08c
    sb      x10, 8(x23)                     # 0xaaaaa090  # byte at +8 = 0x5a
    addi    x11, x0, -5                     # 0xaaaaa094  # 0xfffffffb
    sb      x11, 9(x23)                     # 0xaaaaa098  # byte at +9 = 0xfb (-5 signed)
    addi    x12, x0, 0x123                  # 0xaaaaa09c
    slli    x12, x12, 4                     # 0xaaaaa0a0  # x12 = 0x1230
    addi    x12, x12, 0x45                  # 0xaaaaa0a4  # x12 = 0x1275 -> halfword at +10
    sh      x12, 10(x23)                    # 0xaaaaa0a8  # bytes [+11:+10] = 0x1275
    lw      x13, 8(x23)                     # 0xaaaaa0ac  # word at +8 = 0x1275fb5a
    lui     x14, 0x12760                    # 0xaaaaa0b0  # 0x12760000
    addi    x14, x14, -0x4a6                # 0xaaaaa0b4  # 0x12760000 - 1190 = 0x1275fb5a
    bne     x13, x14, t2_bad_fwd            # 0xaaaaa0b8
    lb      x15, 9(x23)                     # 0xaaaaa0bc  # forwarded signed byte -5
    addi    x16, x0, -5                     # 0xaaaaa0c0
    bne     x15, x16, t2_bad_fwd            # 0xaaaaa0c4
    lbu     x15, 9(x23)                     # 0xaaaaa0c8  # forwarded unsigned byte 251
    addi    x16, x0, 251                    # 0xaaaaa0cc
    bne     x15, x16, t2_bad_fwd            # 0xaaaaa0d0
    addi    x28, x28, 17                    # 0xaaaaa0d4
    jal     x0, t3_disambiguation           # 0xaaaaa0d8

t2_bad_fwd:                                 # 0xaaaaa0dc
    addi    x31, x0, 201                    # 0xaaaaa0dc
    jal     x0, test_fail                   # 0xaaaaa0e0

# ------------------------------------------------------------------------------
# Test 3: Memory disambiguation (same vs. distinct addresses & late store addr)
# ------------------------------------------------------------------------------
t3_disambiguation:                          # 0xaaaaa0e4
    addi    x10, x0, 77                     # 0xaaaaa0e4
    sw      x10, 16(x23)                    # 0xaaaaa0e8  # mem[+16] = 77
    addi    x11, x0, 88                     # 0xaaaaa0ec
    sw      x11, 20(x23)                    # 0xaaaaa0f0  # mem[+20] = 88

    # Compute store target address through ALU chain while a younger load reads +16
    addi    x8, x23, 12                     # 0xaaaaa0f4
    addi    x8, x8, 4                       # 0xaaaaa0f8  # x8 = x23 + 16 (same address as older store!)
    addi    x12, x0, 99                     # 0xaaaaa0fc
    lw      x13, 16(x23)                    # 0xaaaaa100  # load from x23 + 16
    sw      x12, 0(x8)                      # 0xaaaaa104  # store 99 to x23 + 16
    lw      x14, 16(x23)                    # 0xaaaaa108  # must now see 99
    lw      x15, 20(x23)                    # 0xaaaaa10c  # distinct address must remain 88

    bne     x14, x12, t3_bad_alias          # 0xaaaaa110
    bne     x15, x11, t3_bad_alias          # 0xaaaaa114
    addi    x28, x28, 19                    # 0xaaaaa118
    jal     x0, t4_speculative_flush        # 0xaaaaa11c

t3_bad_alias:                               # 0xaaaaa120
    addi    x31, x0, 301                    # 0xaaaaa120
    jal     x0, test_fail                   # 0xaaaaa124

# ------------------------------------------------------------------------------
# Test 4: Speculative flushes (squashed stores & loads must not leak state)
# ------------------------------------------------------------------------------
t4_speculative_flush:                       # 0xaaaaa128
    addi    x10, x0, 42                     # 0xaaaaa128
    sw      x10, 24(x23)                    # 0xaaaaa12c  # committed baseline: mem[+24] = 42
    addi    x11, x0, 10                     # 0xaaaaa130
    addi    x12, x0, 20                     # 0xaaaaa134

    # Branch not taken (x11 == x12 is false): instructions after beq are speculative
    # until resolved, and any fake branch target would be wrong-path
    beq     x11, x12, t4_wrong_path_store   # 0xaaaaa138
    addi    x28, x28, 23                    # 0xaaaaa13c
    jal     x0, t4_check_flush_mem          # 0xaaaaa140

t4_wrong_path_store:                        # 0xaaaaa144
    addi    x13, x0, -1                     # 0xaaaaa144  # wrong-path value (-1)
    sw      x13, 24(x23)                    # 0xaaaaa148  # speculative store must be squashed
    lw      x14, 24(x23)                    # 0xaaaaa14c  # speculative load
    addi    x28, x28, 99                    # 0xaaaaa150  # wrong-path signature update
    jal     x0, test_fail                   # 0xaaaaa154

t4_check_flush_mem:                         # 0xaaaaa158
    lw      x15, 24(x23)                    # 0xaaaaa158  # verify mem[+24] is still 42
    bne     x15, x10, t4_bad_flush          # 0xaaaaa15c
    addi    x28, x28, 29                    # 0xaaaaa160
    jal     x0, t5_rob_lsq_pressure         # 0xaaaaa164

t4_bad_flush:                               # 0xaaaaa168
    addi    x31, x0, 401                    # 0xaaaaa168
    jal     x0, test_fail                   # 0xaaaaa16c

# ------------------------------------------------------------------------------
# Test 5: ROB & LSQ capacity pressure (burst of stores, loads, and ALU ops)
# ------------------------------------------------------------------------------
t5_rob_lsq_pressure:                        # 0xaaaaa170
    addi    x10, x0, 0                      # 0xaaaaa170  # loop index i = 0
    addi    x11, x0, 64                     # 0xaaaaa174  # 64 iterations -> 256 stores + 256 loads
    addi    x12, x0, 0                      # 0xaaaaa178  # running sum

t5_pressure_loop:                           # 0xaaaaa17c
    bge     x10, x11, t5_pressure_verify    # 0xaaaaa17c

    # Unrolled 4-store / 4-load burst per iteration to stress ROB & LSQ queues
    addi    x13, x10, 1                     # 0xaaaaa180
    sw      x13, 32(x23)                    # 0xaaaaa184
    addi    x14, x10, 2                     # 0xaaaaa188
    sw      x14, 36(x23)                    # 0xaaaaa18c
    addi    x15, x10, 3                     # 0xaaaaa190
    sw      x15, 40(x23)                    # 0xaaaaa194
    addi    x16, x10, 4                     # 0xaaaaa198
    sw      x16, 44(x23)                    # 0xaaaaa19c

    lw      x5, 32(x23)                     # 0xaaaaa1a0
    lw      x6, 36(x23)                     # 0xaaaaa1a4
    lw      x7, 40(x23)                     # 0xaaaaa1a8
    lw      x17, 44(x23)                    # 0xaaaaa1ac

    add     x5, x5, x6                      # 0xaaaaa1b0
    add     x7, x7, x17                     # 0xaaaaa1b4
    add     x5, x5, x7                      # 0xaaaaa1b8
    add     x12, x12, x5                    # 0xaaaaa1bc

    addi    x10, x10, 1                     # 0xaaaaa1c0
    jal     x0, t5_pressure_loop            # 0xaaaaa1c4

t5_pressure_verify:                         # 0xaaaaa1c8
    # Each of 64 iterations adds (i+1)+(i+2)+(i+3)+(i+4) = 4*i + 10
    # Sum over i=0..63: 4 * (63*64/2) + 64*10 = 4 * 2016 + 640 = 8064 + 640 = 8704
    lw      x5, 32(x23)                     # 0xaaaaa1c8  # last iteration i=63 -> 64
    lw      x6, 36(x23)                     # 0xaaaaa1cc  # 65
    lw      x7, 40(x23)                     # 0xaaaaa1d0  # 66
    lw      x17, 44(x23)                    # 0xaaaaa1d4  # 67

    addi    x8, x0, 64                      # 0xaaaaa1d8
    bne     x5, x8, t5_bad_pressure         # 0xaaaaa1dc
    addi    x8, x0, 65                      # 0xaaaaa1e0
    bne     x6, x8, t5_bad_pressure         # 0xaaaaa1e4
    addi    x8, x0, 66                      # 0xaaaaa1e8
    bne     x7, x8, t5_bad_pressure         # 0xaaaaa1ec
    addi    x8, x0, 67                      # 0xaaaaa1f0
    bne     x17, x8, t5_bad_pressure        # 0xaaaaa1f4

    # Check accumulated sum = 8704 (0x2200)
    lui     x9, 2                           # 0xaaaaa1f8  # 0x2000 (8192)
    addi    x9, x9, 512                     # 0xaaaaa1fc  # 8192 + 512 = 8704
    bne     x12, x9, t5_bad_pressure        # 0xaaaaa200

    addi    x28, x28, 31                    # 0xaaaaa204
    jal     x0, test_pass                   # 0xaaaaa208

t5_bad_pressure:                            # 0xaaaaa20c
    addi    x31, x0, 501                    # 0xaaaaa20c
    jal     x0, test_fail                   # 0xaaaaa210

# ------------------------------------------------------------------------------
# Clean termination (no infinite loops, bounded instructions)
# ------------------------------------------------------------------------------
test_pass:                                  # 0xaaaaa214
    addi    x29, x28, 0                     # 0xaaaaa214  # snapshot final signature in x29
    addi    x30, x0, 1                      # 0xaaaaa218  # status = PASS (1)
    jal     x0, test_halt                   # 0xaaaaa21c

test_fail:                                  # 0xaaaaa220
    addi    x29, x28, 0                     # 0xaaaaa220  # snapshot signature at failure in x29
    addi    x30, x0, 2                      # 0xaaaaa224  # status = FAIL (2)

test_halt:                                  # 0xaaaaa228
    slti x0, x0, -256                       # 0xaaaaa228

# ------------------------------------------------------------------------------
# Scratch RAM block (_data)
# ------------------------------------------------------------------------------
.section .data
.globl _data
.balign 4
_data:
    .space 128