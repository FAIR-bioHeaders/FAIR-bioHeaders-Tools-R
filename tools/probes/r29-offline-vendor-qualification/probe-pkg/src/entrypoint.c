// Forward routine registration from C to Rust (extendr 0.9 pattern).
#include <Rinternals.h>
#include <R_ext/Rdynload.h>

void R_init_r28extendrprobe_extendr(void *dll);
void register_extendr_panic_hook(void);

void R_init_r28extendrprobe(void *dll) {
    register_extendr_panic_hook();
    R_init_r28extendrprobe_extendr(dll);
}
