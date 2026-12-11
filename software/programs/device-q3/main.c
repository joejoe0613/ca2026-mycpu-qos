#include <stdint.h>
#include <stdio.h>

#define STORE_COUNT 32
#define PUTC_ADDR 0x10001004u

static volatile uint32_t ram_word;

#define RUN_LOOP(label, target)                            \
    __asm__ volatile(                                      \
        "mv t0, %[count]\n"                                \
        ".global " #label "\n" #label                      \
        ":\n"                                              \
        "sw %[value], 0(%[addr])\n"                        \
        "addi t0, t0, -1\n"                                \
        "nop\n"                                            \
        "nop\n"                                            \
        "bnez t0, " #label "\n"                            \
        :                                                  \
        : [addr] "r"(target), [value] "r"((uint32_t) 'A'), \
          [count] "r"(STORE_COUNT)                         \
        : "t0", "memory")

int main(void)
{
    // Loop A: RAM stores
    RUN_LOOP(q3_ram_loop, &ram_word);

    // Loop B: SimCtrl PUTC stores
    RUN_LOOP(q3_putc_loop, (volatile uint32_t *) PUTC_ADDR);

    printf("\n");

    if (ram_word != (uint32_t) 'A') {
        printf("device-q3: FAIL\n");
        return 1;
    }

    printf("device-q3: PASS\n");
    return 0;
}
