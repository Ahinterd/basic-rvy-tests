/* SPDX-License-Identifier: BSD-2-Clause
 *
 * YMODEW clears the tag of rd and leaves the CHERI execution mode unchanged
 * if cs1 is sealed or fails any integrity check; only otherwise, and only if
 * cs1 grants X, does it set the mode from bit 0 of rs2.
 *
 * Each input is the root capability in one mode, rebuilt untagged with YHIW,
 * and YMODEW requests the other mode, so an update would show up as changed
 * metadata. The defects are:
 *
 *  - Non-zero reserved metadata bits: RESERVED0, and on RV64 also RESERVED1
 *    (pesbt[59:53]).
 *  - Malformed bounds: E == CAP_MAX_E with B != 0, and E == CAP_MAX_E - 1
 *    with B[MW - 1] != 0.
 *
 * The control applies the same YMODEW to the metadata without a defect and
 * must see the mode change, so a YMODEW that never updates cannot pass.
 */
#define TEST_NAME "ymodew-integrity"
#include "testmacros.h"
#include "exceptions.h"

#if __riscv_xlen == 64
#define PESBT_RESERVED0_BIT (1 << 28)
#define PESBT_RESERVED1_BIT (1 << 53)
#define EBT_BMSB_BIT        (1 << 13)
#else
#define PESBT_RESERVED0_BIT (1 << 21)
#define EBT_BMSB_BIT        (1 << 9)
#endif

#define int_meta s1              /* metadata of the root in Integer Pointer Mode */
#define cap_meta s7              /* metadata of the root in Capability Pointer Mode */

/*
 * \meta with \defect ORed in must come back from YMODEW unchanged and
 * untagged, whichever mode is requested. Clobbers a1, a2, t0, t1, t2.
 */
.macro EXPECT_YMODEW_NO_UPDATE meta, defect
    li   t0, \defect
    or   t0, \meta, t0
    YHIW a1, s2, t0
    li   t1, CHERI_MODE_CAP
    YMODEW a2, a1, t1
    EXPECT_TAG a2, 0
    YHIR t2, a2
    EXPECT_EQ t2, t0
    li   t1, CHERI_MODE_INT
    YMODEW a2, a1, t1
    EXPECT_TAG a2, 0
    YHIR t2, a2
    EXPECT_EQ t2, t0
.endm

.option norvc
.section .text
.globl _start
_start:
    SETUP_TRAPS

    csrrs s0, CSR_DDC, x0
    li   t0, CHERI_MODE_INT
    YMODEW a0, s0, t0
    ASSERT_TAG a0, 1
    YHIR int_meta, a0
    li   t0, CHERI_MODE_CAP
    YMODEW a0, s0, t0
    ASSERT_TAG a0, 1
    YHIR cap_meta, a0
    ASSERT_NE int_meta, cap_meta
    lla  s2, buf                 /* address for the YHIW-built capabilities */

    NEXT_TEST "ymodew switches the mode of an untagged capability with well-formed metadata"
    YHIW a1, s2, int_meta
    li   t1, CHERI_MODE_CAP
    YMODEW a2, a1, t1
    YHIR t2, a2
    EXPECT_EQ t2, cap_meta
    YHIW a1, s2, cap_meta
    li   t1, CHERI_MODE_INT
    YMODEW a2, a1, t1
    YHIR t2, a2
    EXPECT_EQ t2, int_meta
    EXPECT_NO_TRAP

    NEXT_TEST "ymodew leaves the mode unchanged for metadata with non-zero reserved bits"
    EXPECT_YMODEW_NO_UPDATE int_meta, PESBT_RESERVED0_BIT
    EXPECT_YMODEW_NO_UPDATE cap_meta, PESBT_RESERVED0_BIT
#if __riscv_xlen == 64
    EXPECT_YMODEW_NO_UPDATE int_meta, PESBT_RESERVED1_BIT
    EXPECT_YMODEW_NO_UPDATE cap_meta, PESBT_RESERVED1_BIT
#endif
    EXPECT_NO_TRAP

    /* Root metadata has E = CAP_MAX_E (EF=0, TE=0, BE=0) and B=0. */
    NEXT_TEST "ymodew leaves the mode unchanged for metadata with malformed bounds"
    EXPECT_YMODEW_NO_UPDATE int_meta, (1 << 3)
    EXPECT_YMODEW_NO_UPDATE cap_meta, (1 << 3)
    EXPECT_YMODEW_NO_UPDATE int_meta, (EBT_BMSB_BIT | 1)
    EXPECT_YMODEW_NO_UPDATE cap_meta, (EBT_BMSB_BIT | 1)
    EXPECT_NO_TRAP

    TEST_PASS
fail:
    TEST_FAIL

TRAP_HANDLER

.section .bss
.balign 64
buf:
    .space 64
