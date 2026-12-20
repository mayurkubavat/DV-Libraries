// toy_main.cpp - runs one vector on the C++ toy library.
//   toy <file.vec> <results.txt>   exit status = failures (capped at 1)
#include <cstdio>

#include "toy_lib.h"

// toy <file.vec> <results.txt>
int main(int argc, char** argv) {
  if (argc < 3) {
    std::printf("usage: %s <file.vec> <results.txt>\n", argv[0]);
    return 2;
  }
  toy_lib lib;
  dv_vec::runner r(lib, argv[1], argv[2]);
  return r.run() ? 1 : 0;
}
