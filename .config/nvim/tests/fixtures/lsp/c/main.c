#include <stdio.h>

static const char *greet(void) { return "Hello"; }

int main(void) {
    puts(greet());
    return 0;
}
