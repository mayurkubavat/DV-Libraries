/* malloc.h for macOS: UVM 2020.3.1 src/dpi/uvm_dpi.h includes <malloc.h>, which
   macOS does not have. Put this folder on the include path on Darwin only. */
#pragma once
#include <stdlib.h>
#include <malloc/malloc.h>
