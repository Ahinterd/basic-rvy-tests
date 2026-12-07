/* SPDX-License-Identifier: BSD-2-Clause
 *
 * A capability written to mtvec or stvec loses its tag only if an address
 * the trap vector can observe is not representable. In Direct mode that is
 * just BASE; only Vectored mode can also reach BASE + 4 * cause.
 *
 * The capability is [victim, victim + 64), so E = 0 and its representable
 * region ends at rep_top = victim + REP_ABOVE. BASE is placed 16 bytes below
 * rep_top: BASE itself is representable, but BASE + 4 * cause is not for any
 * cause >= 4. Every hart has the machine timer interrupt (cause 7), so the
 * Vectored range is unrepresentable whatever the highest implemented cause.
 *
 *  - Direct mode keeps the tag and the address.
 *  - Vectored mode, as the control, clears the tag and keeps the address, so
 *    the Direct case cannot pass merely because the vector range is never
 *    checked.
 */
#define TEST_NAME "xtvec-direct-mode"
#include "testmacros.h"
#include "exceptions.h"

#if __riscv_xlen == 64
#define REP_ABOVE 0x3000
#else
#define REP_ABOVE 0x300
#endif
#define BASE_BELOW_REP_TOP 16

.option norvc
.section .text
.globl _start
_start:
    SETUP_TRAPS

    YMODESWY                     /* capability mode: csrw takes the full capability */

    csrrs s0, CSR_DDC, x0
    csrrs s2, CSR_MTVEC, x0      /* the active trap handler */

    lla   s1, victim
    YADDRW a0, s0, s1
    li   t0, 64
    YBNDSW a0, a0, t0            /* a0: [victim, victim + 64), E = 0 */
    li   t0, REP_ABOVE - BASE_BELOW_REP_TOP
    add  s1, s1, t0              /* s1 = BASE, 16 bytes below rep_top */
    YADDRW a0, a0, s1            /* a0: cursor = BASE | 0 (Direct) */
    ASSERT_TAG a0, 1             /* BASE itself is representable */
    addi s7, s1, 1
    YADDRW a3, a0, s7            /* a3: cursor = BASE | 1 (Vectored) */
    ASSERT_TAG a3, 1

    NEXT_TEST "mtvec keeps the tag in direct mode when only base + 4 * cause is unrepresentable"
    csrw CSR_MTVEC, a0
    csrrs a1, CSR_MTVEC, x0
    csrw CSR_MTVEC, s2           /* restore handler immediately */
    EXPECT_TAG a1, 1
    EXPECT_EQ a1, s1
    EXPECT_NO_TRAP

    NEXT_TEST "mtvec detags in vectored mode when base + 4 * cause is unrepresentable"
    csrw CSR_MTVEC, a3
    csrrs a1, CSR_MTVEC, x0
    csrw CSR_MTVEC, s2
    EXPECT_TAG a1, 0
    EXPECT_EQ a1, s7
    EXPECT_NO_TRAP

    NEXT_TEST "stvec keeps the tag in direct mode when only base + 4 * cause is unrepresentable"
    csrw CSR_STVEC, a0
    csrrs a1, CSR_STVEC, x0
    EXPECT_TAG a1, 1
    EXPECT_EQ a1, s1
    EXPECT_NO_TRAP

    NEXT_TEST "stvec detags in vectored mode when base + 4 * cause is unrepresentable"
    csrw CSR_STVEC, a3
    csrrs a1, CSR_STVEC, x0
    EXPECT_TAG a1, 0
    EXPECT_EQ a1, s7
    EXPECT_NO_TRAP

    YMODESWI
    TEST_PASS
fail:
    YMODESWI
    TEST_FAIL

TRAP_HANDLER

    .section .data
    .balign 4096
victim:
    .space  64
