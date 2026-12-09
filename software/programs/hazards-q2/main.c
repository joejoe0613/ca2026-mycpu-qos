#include <stdint.h>
#include <stdio.h>

#define LOOPS 32

static volatile uint32_t cell[2] __attribute__((aligned(8)));

int main(void)
{
    uintptr_t half_addr = (uintptr_t) cell >> 1;

    cell[0] = 0;
    cell[1] = 0;

    asm volatile(
        "mv t1, %[addr]\n"
        "li t0, %[loops]\n"

        "q2_loop:\n"

        /* Isolate the hazard sequence. */
        "nop\n"
        "nop\n"
        "nop\n"
        "nop\n"

        /* Producer and consumer. */
        "q2_producer:\n"
        "add a1, t1, t1\n"

        "q2_consumer:\n"
        "sw t1, 4(a1)\n"

        "nop\n"
        "nop\n"
        "nop\n"
        "nop\n"

        /* Loop control without extra data stalls. */
        "addi t0, t0, -1\n"
        "nop\n"
        "nop\n"

        "q2_branch:\n"
        "bne t0, zero, q2_loop\n"

        "q2_end:\n"

        :
        : [addr] "r"(half_addr), [loops] "i"(LOOPS)
        : "t0", "t1", "a1", "memory");

    if (cell[0] == 0 && cell[1] == (uint32_t) half_addr) {
        puts("hazards-q2: PASS");
        return 0;
    }

    puts("hazards-q2: FAIL");
    return 1;
}