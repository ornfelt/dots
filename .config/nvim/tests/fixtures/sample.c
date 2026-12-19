#include <stdio.h>

static const char *greet(void) { return "hello c"; }

int main(void) {
    printf("%s\n", greet());
    return 0;
}
