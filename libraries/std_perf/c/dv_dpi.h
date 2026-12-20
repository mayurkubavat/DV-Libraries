// dv_dpi.h - shared conventions for DPI-C libraries.
//
// Rules every module follows:
//  * Every DPI entry point is declared DV_API: C linkage (Verilator compiles
//    .c files with a C++ compiler, so without extern "C" the symbol is
//    mangled and the link fails) and default visibility (the .so is built
//    with -fvisibility=hidden so helpers never clash with simulator symbols).
//  * Objects cross the boundary as chandle. Each object starts with a
//    dv_hdr_t carrying a per-type magic number, checked on every call, so a
//    stale or wrong-type handle gives an error instead of a segfault.
//  * Functions return int status (DV_OK or a negative DV_ERR_*) unless they
//    return a value; the message for the last error is dv_dpi_last_error().
//  * Strings returned to SV are copied into a thread-local ring of buffers.
//    SV copies them on return, so the pointer only has to live until then.
//  * No C++ exception and no abort() ever crosses into the simulator.
#ifndef DV_DPI_H
#define DV_DPI_H

#include <stddef.h>
#include <stdint.h>
#include "svdpi.h"

#ifdef __cplusplus
#define DV_EXTERN_C extern "C"
#else
#define DV_EXTERN_C
#endif
#define DV_API DV_EXTERN_C __attribute__((visibility("default")))

#ifdef __cplusplus
extern "C" {
#endif

enum {
  DV_OK = 0,
  DV_ERR_ARG = -1,
  DV_ERR_HANDLE = -2,
  DV_ERR_IO = -3,
  DV_ERR_PARSE = -4,
  DV_ERR_NOMEM = -5,
  DV_ERR_NOTFOUND = -6,
  DV_ERR_UNSUPPORTED = -7
};

typedef struct {
  uint32_t magic;
} dv_hdr_t;

#define DV_MAGIC_MEM 0x4d454d31u   /* MEM1 */
#define DV_MAGIC_CRC 0x43524331u   /* CRC1 */
#define DV_MAGIC_RE 0x52454731u    /* REG1 */
#define DV_MAGIC_JSON 0x4a534e31u  /* JSN1 */
#define DV_MAGIC_DEAD 0xdeadbeefu

void dv_set_error(const char* fmt, ...);
const char* dv_ret_str(const char* s);
void* dv_check_handle(void* h, uint32_t magic, const char* fn);

size_t dv_arr_len(const svOpenArrayHandle a);
int dv_arr_n(const svOpenArrayHandle a, int n, size_t* out, const char* fn);
uint8_t* dv_arr_bytes(const svOpenArrayHandle a);
void dv_arr_get(const svOpenArrayHandle a, uint8_t* dst, size_t n);
void dv_arr_put(const svOpenArrayHandle a, const uint8_t* src, size_t n);

#define DV_HANDLE(type, var, h, magic, fn, err) \
  type* var = (type*)dv_check_handle((h), (magic), (fn)); \
  if (!var) return err

#ifdef __cplusplus
}
#endif
#endif
