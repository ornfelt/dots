#include <iostream>
#include <string>

static std::string greet(const std::string &name) { return "hello " + name; }

int main() {
    std::cout << greet("cpp") << std::endl;
    return 0;
}
