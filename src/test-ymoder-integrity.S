/* SPDX-License-Identifier: BSD-2-Clause
 *
 * YMODER sets rd to 0 if cs1 does not grant X or fails any integrity check;
 * otherwise rd is the CHERI execution mode of cs1.
 *
 * Every input is the root capability switched to Integer Pointer Mode (so a
 * well-formed copy reads back as 1, which a 0 cannot be mistaken for) and
 * rebuilt untagged with YHIW, with one defect added to the metadata:
 *
 *  - Non-zero reserved metadata bits: RESERVED0, and on RV64 also RESERVED1
 *    (pesbt[59:53]).
 *  - Malformed bounds: E == CAP_MAX_E with B != 0, and E == CAP_MAX_E - 1
 *    with B[MW - 1] != 0.
 *
 * The control reads the same metadata without the defect and must report
 * Integer Pointer Mode, so a YMODER that always returns 0 cannot pass.
 */
#define TEST_NAME "ymoder-integrity"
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
    lla  s2, buf                 /* address for the YHIW-built capabilities */

    NEXT_TEST "ymoder reports integer pointer mode for well-formed metadata"
    YMODER t1, a0
    li   t2, CHERI_MODE_INT
    EXPECT_EQ t1, t2
    YHIW a1, s2, int_meta        /* untagged, but passes every integrity check */
    YMODER t1, a1
    EXPECT_EQ t1, t2
    EXPECT_NO_TRAP

    NEXT_TEST "ymoder returns 0 for metadata with non-zero reserved bits"
    li   t0, PESBT_RESERVED0_BIT
    or   t0, int_meta, t0
    YHIW a1, s2, t0
    YMODER t1, a1
    EXPECT_ZERO t1
#if __riscv_xlen == 64
    li   t0, PESBT_RESERVED1_BIT
    or   t0, int_meta, t0
    YHIW a1, s2, t0
    YMODER t1, a1
    EXPECT_ZERO t1
#endif
    EXPECT_NO_TRAP

    /* Root metadata has E = CAP_MAX_E (EF=0, TE=0, BE=0) and B=0. */
    NEXT_TEST "ymoder returns 0 for metadata with malformed bounds"
    ori  t0, int_meta, (1 << 3)  /* E = CAP_MAX_E with B != 0 */
    YHIW a1, s2, t0
    YMODER t1, a1
    EXPECT_ZERO t1
    li   t0, EBT_BMSB_BIT | 1    /* E = CAP_MAX_E - 1 with B[MW-1] = 1 */
    or   t0, int_meta, t0
    YHIW a1, s2, t0
    YMODER t1, a1
    EXPECT_ZERO t1
    EXPECT_NO_TRAP

    TEST_PASS
fail:
    TEST_FAIL

TRAP_HANDLER

.section .bss
.balign 64
buf:
    .space 64
