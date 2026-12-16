function text = ob_engine_source ()
  % C source of the precompiled engine behind accelerate = 'engine'.
  %
  %   text = ob_engine_source ()
  %
  % The C is kept verbatim in the block comment at the end of this file,
  % between the OB_ENGINE_SOURCE_BEGIN and OB_ENGINE_SOURCE_END marker
  % lines, and read back through mfilename: the package installs only .m
  % files (doc/PACKAGE_LAYOUT.md), and a comment needs no escaping.  CRLF
  % line ends are normalized to LF.  The Dormand-Prince tables (ob_ode_a,
  % ob_ode_b, ob_ode_c, ob_ode_e) are spliced in from ob_c_ode45_lines at
  % the OB_ENGINE_ODE45_TABLES placeholder, so the engine and the per-model
  % C use the same constant text.  The result is memoized for the session.
  % A missing marker or table line raises octave_blocks:accelerate_unavailable.
  %
  % The engine (one MEX file per Octave version, platform, compiler and
  % source, built by ob_accelerate) runs a program that ob_engine_program
  % builds from a flat model:
  %
  %   [values, ticks, status, failed, steps, message, call, log] = ob_engine_<key> (program, t)
  %
  % with the outputs of the per-model gateway (ob_accelerate_gateway).
  % Every routine mirrors, operation by operation, the C that ob_codegen,
  % ob_c_schedule_lines, ob_c_ode45_lines and ob_c_ode_adapter emit for the
  % flat path, so that a compiler given the same flags rounds every
  % operation the same way; see the comments in the C and doc/CODEGEN.md.
  persistent memo
  if (! isempty (memo))
    text = memo;
    return;
  endif
  file = [mfilename('fullpath') '.m'];
  try
    raw = fileread (file);
  catch err
    unavailable ('cannot read %s: %s', file, err.message);
  end_try_catch
  raw = strrep (raw, "\r\n", "\n");
  % The markers are built from pieces so that only the comment holds them.
  first = ['/* OB_ENGINE_SOURCE_' 'BEGIN */' "\n"];
  last = ["\n" '/* OB_ENGINE_SOURCE_' 'END */'];
  starts = strfind (raw, first);
  ends = strfind (raw, last);
  if (numel (starts) != 1 || numel (ends) != 1 || ends(1) < starts(1))
    unavailable ('the source markers are missing or repeated in %s', file);
  endif
  body = [raw(starts(1) + numel (first):ends(1)) ];
  placeholder = ['/* OB_ENGINE_ODE45_' 'TABLES */'];
  if (numel (strfind (body, placeholder)) != 1)
    unavailable ('the ode45 table placeholder is missing or repeated');
  endif
  body = strrep (body, placeholder, strjoin (ode45_tables (), "\n"));
  memo = body;
  text = memo;
endfunction

function tables = ode45_tables ()
  % The four Butcher table lines of the per-model ode45 kernel, from the
  % emitter itself (one plain continuous state; the tables do not depend on
  % the model).
  entry = struct ('id', 1, 'state', 0, 'size', 1, 'source', 0, 'output', 0, ...
                  'limited', false, 'level', false, 'reset', 0);
  o = struct ('solver', 'ode45', 'count', 1, 'entries', entry, 'reltol', 1e-6, ...
              'abstol', 1e-9, 'maxstep', Inf, 'delays', false, 'count_steps', true, 'points', 0);
  lines = ob_c_ode45_lines (o);
  heads = {'static const double ob_ode_a[6][5] = {', 'static const double ob_ode_b[7] = {', ...
           'static const double ob_ode_c[6] = {', 'static const double ob_ode_e[7] = {'};
  tables = cell (1, numel (heads));
  for k = 1:numel (heads)
    found = find (strncmp (lines, heads{k}, numel (heads{k})));
    if (numel (found) != 1)
      unavailable ('the ode45 table line ''%s'' is missing or repeated', heads{k});
    endif
    tables{k} = lines{found};
  endfor
endfunction

function unavailable (varargin)
  error ('octave_blocks:accelerate_unavailable', '%s', ...
         ['ob_accelerate: cannot assemble the engine source: ' sprintf(varargin{:})]);
endfunction

%{
/* OB_ENGINE_SOURCE_BEGIN */
/* Octave Blocks precompiled engine (accelerate = 'engine'), program format 1.
 *
 *   [values, ticks, status, failed, steps, message, call, log] = ob_engine_<key> (program, t)
 *
 * program is the code struct that ob_engine_program builds:
 *   header  int32 [format solver value_count state_count] (solver 0 rk4, 1 ode45)
 *   ops     int32 10 x op_count records in execution order (see e_eval)
 *   pool    double constants (Constant and Gain values, Step, Saturation,
 *           Dead Zone and Switch parameters, initial states)
 *   init    int32 3 x n {state offset, count, pool offset}: initial states
 *   cont    int32 3 x n {state offset, count, value offset of the input}:
 *           continuous states (Integrators in block id order)
 *   steps   double Step switching times (block id order)
 *   ode     double [reltol abstol maxstep] (ode45; ignored by rk4)
 * The outputs are those of the per-model accelerator gateway: values
 * (value_count x numel (t)), ticks (0 x numel (t): no explicit clocks),
 * status (0, 1, 2 or 7; -1 without a worker thread), failed (one-based
 * sample of a failure, 0 on success), steps (integration steps), message
 * (''), call (0) and log (0 x 5).
 *
 * Every routine below mirrors the C that ob_codegen, ob_c_schedule_lines,
 * ob_c_ode45_lines and ob_c_ode_adapter emit for the flat path, operation by
 * operation and in the same order; the emitted compile-time sizes are
 * program fields here.  Built with ob_accelerate's flags (-O2
 * -ffp-contract=off), every floating-point operation then rounds as in the
 * per-model MEX file.  The simulation runs on a new worker thread exactly
 * like the gateway's (same floating-point environment); the program is
 * validated, and every buffer and output allocated, on Octave's thread
 * before it starts.  A program that fails validation raises
 * octave_blocks:accelerate_engine_program and never runs.  Everything is
 * static except mexFunction, so no symbol can interpose with another MEX
 * file loaded RTLD_GLOBAL. */
#include <math.h>
#include <stddef.h>
#include <string.h>
#include <float.h>
#include <stdio.h>
#include <stdlib.h>
#include "mex.h"
#if defined(_WIN32)
/* The Win32 declarations the gateway uses, copied from the mingw-w64
   headers instead of including <windows.h>, whose parsing took about
   0.3 s of every first compile.  Each type, constant and prototype is
   the header's own, so a later #include <windows.h> would only repeat
   them (identical typedefs and macros are valid C).  A typedef or
   prototype that differed would be a conflicting-types error; a macro
   that differed would only warn (or, under #ifndef, not even that), so
   every macro body is copied token for token from the headers.  UNICODE
   is not defined in mkoctfile builds, so the CreateEvent macro selects
   CreateEventA, which is called directly. */
typedef void *HANDLE;                                   /* winnt.h */
#ifndef __LP64__
typedef unsigned long DWORD;                            /* minwindef.h: unsigned __LONG32 */
#else
typedef unsigned int DWORD;
#endif
typedef int WINBOOL;                                    /* minwindef.h */
typedef void *LPVOID;                                   /* minwindef.h */
typedef DWORD *LPDWORD;                                 /* minwindef.h */
typedef const char *LPCSTR;                             /* winnt.h: CONST CHAR * */
#ifdef _WIN64
typedef unsigned long long SIZE_T;                      /* basetsd.h: ULONG_PTR, unsigned __int64 */
#else
typedef unsigned long SIZE_T;
#endif
typedef struct _SECURITY_ATTRIBUTES *LPSECURITY_ATTRIBUTES; /* minwinbase.h (only passed as NULL) */
#ifndef WINAPI                                          /* minwindef.h */
#if defined(_ARM_)
#define WINAPI
#else
#define WINAPI __stdcall
#endif
#endif
typedef DWORD (WINAPI *PTHREAD_START_ROUTINE) (LPVOID lpThreadParameter); /* minwinbase.h */
typedef PTHREAD_START_ROUTINE LPTHREAD_START_ROUTINE;
#ifndef FALSE                                           /* minwindef.h */
#define FALSE 0
#endif
#define STATUS_WAIT_0 ((DWORD)0x00000000)               /* winnt.h */
#define WAIT_OBJECT_0 ((STATUS_WAIT_0) + 0)             /* winbase.h */
#define STACK_SIZE_PARAM_IS_A_RESERVATION 0x10000       /* winbase.h */
#define INFINITE 0xffffffff                             /* winbase.h */
/* kernel32 imports, WINBASEAPI (DECLSPEC_IMPORT) as in the headers. */
__declspec (dllimport) HANDLE WINAPI CreateThread (LPSECURITY_ATTRIBUTES lpThreadAttributes, SIZE_T dwStackSize, LPTHREAD_START_ROUTINE lpStartAddress, LPVOID lpParameter, DWORD dwCreationFlags, LPDWORD lpThreadId); /* processthreadsapi.h */
__declspec (dllimport) HANDLE WINAPI CreateEventA (LPSECURITY_ATTRIBUTES lpEventAttributes, WINBOOL bManualReset, WINBOOL bInitialState, LPCSTR lpName); /* synchapi.h */
__declspec (dllimport) WINBOOL WINAPI SetEvent (HANDLE hEvent); /* synchapi.h */
__declspec (dllimport) DWORD WINAPI WaitForSingleObject (HANDLE hHandle, DWORD dwMilliseconds); /* synchapi.h */
__declspec (dllimport) DWORD WINAPI WaitForMultipleObjects (DWORD nCount, const HANDLE *lpHandles, WINBOOL bWaitAll, DWORD dwMilliseconds); /* winbase.h */
__declspec (dllimport) WINBOOL WINAPI CloseHandle (HANDLE hObject); /* handleapi.h */
#elif defined(OB_ACCEL_PTHREAD)
#include <pthread.h>
#endif

/* Record fields are read as int: the program's tables are int32. */
typedef char e_int_is_32_bits[sizeof(int) == 4 ? 1 : -1];

enum { OB_OK = 0, OB_BAD_ARGUMENT = 1, OB_NONFINITE = 2, OB_STEP_FAILED = 7 };
enum { E_FORMAT = 1, E_FIELDS = 10, E_VALUE_LIMIT = 134217728 };
enum { E_CONST = 1, E_TIME = 2, E_STEP = 3, E_STATE = 4, E_COPY = 5, E_MUL = 6, E_BINARY = 7,
       E_UNARY = 8, E_SAT = 9, E_DEADZONE = 10, E_SWITCH = 11, E_REDUCE = 12 };

/* The per-model ode45 kernel's Butcher tables, spliced from ob_c_ode45_lines. */
/* OB_ENGINE_ODE45_TABLES */

typedef struct {
  const int *ops; size_t nops;
  const double *pool; size_t npool;
  const int *cont; size_t ncont;
  const int *init; size_t ninit;
  const double *steps; size_t nsteps;
  size_t nvalues, nstates, storage, ode_count;
  int solver;
  double reltol, abstol, maxstep;
  /* Scratch for the emitted code's stack arrays, one arena per call. */
  double *rhs_v, *out_v, *k1, *k2, *k3, *k4, *stage, *ode_state, *ode;
} e_program;

/* ob_model: the context fields the flat Stage-1 subset uses. */
typedef struct {
  double *state, *value;
  double time, start_time, integration_steps;
  int initialized;
} e_model;

/* ---- model evaluation (ob_codegen ob_eval) ---- */

/* ob_multiply, verbatim. */
static void e_multiply(double *out, const double *a, size_t ar, size_t ac,
                       const double *b, size_t br, size_t bc) {
  if (ar * ac == 1) {
    for (size_t i = 0; i < br * bc; ++i) out[i] = a[0] * b[i];
  } else if (br * bc == 1) {
    for (size_t i = 0; i < ar * ac; ++i) out[i] = a[i] * b[0];
  } else {
    for (size_t c = 0; c < bc; ++c) {
      for (size_t r = 0; r < ar; ++r) {
        double value = 0.0;
        for (size_t k = 0; k < ac; ++k) value += a[r + k*ar] * b[k + c*br];
        out[r + c*ar] = value;
      }
    }
  }
}

/* input_expression (ob_codegen): 0 same shape v[o + i], 1 scalar v[o],
   2 column broadcast v[o + (i % rows) + 0 * r], 3 row broadcast
   v[o + 0 + (i / rows) * 1]. */
static double e_input(const double *v, size_t offset, int mode, size_t i, size_t rows) {
  switch (mode) {
    case 0: return v[offset + i];
    case 1: return v[offset];
    case 2: return v[offset + (i % rows)];
    default: return v[offset + (i / rows)];
  }
}

/* Binary expressions (ob_c_function, Sum), one loop per function so that
   every element is computed by the same expression text as the emitter's. */
static void e_binary(double *out, size_t n, const double *v, const int *r) {
  const size_t rows = (size_t)r[4], a = (size_t)r[5], b = (size_t)r[7];
  const int am = r[6], bm = r[8];
#define E_A e_input(v, a, am, i, rows)
#define E_B e_input(v, b, bm, i, rows)
  switch (r[3]) {
    case 1: for (size_t i = 0; i < n; ++i) out[i] = (E_A + E_B); break;
    case 2: for (size_t i = 0; i < n; ++i) out[i] = (E_A - E_B); break;
    case 3: for (size_t i = 0; i < n; ++i) out[i] = (E_A * E_B); break;
    case 4: for (size_t i = 0; i < n; ++i) out[i] = (E_A / E_B); break;
    case 5: for (size_t i = 0; i < n; ++i) out[i] = pow(E_A, E_B); break;
    case 6: for (size_t i = 0; i < n; ++i) out[i] = atan2(E_A, E_B); break;
    case 7: for (size_t i = 0; i < n; ++i) out[i] = hypot(E_A, E_B); break;
    case 8: for (size_t i = 0; i < n; ++i) out[i] = (E_B < E_A ? E_B : E_A); break;
    default: for (size_t i = 0; i < n; ++i) out[i] = (E_B > E_A ? E_B : E_A); break;
  }
#undef E_A
#undef E_B
}

/* Unary expressions (ob_c_function), direct calls as in the emitted C. */
static void e_unary(double *out, size_t n, const double *in, int fn) {
  switch (fn) {
    case 1: for (size_t i = 0; i < n; ++i) out[i] = sin(in[i]); break;
    case 2: for (size_t i = 0; i < n; ++i) out[i] = cos(in[i]); break;
    case 3: for (size_t i = 0; i < n; ++i) out[i] = tan(in[i]); break;
    case 4: for (size_t i = 0; i < n; ++i) out[i] = asin(in[i]); break;
    case 5: for (size_t i = 0; i < n; ++i) out[i] = acos(in[i]); break;
    case 6: for (size_t i = 0; i < n; ++i) out[i] = atan(in[i]); break;
    case 7: for (size_t i = 0; i < n; ++i) out[i] = sinh(in[i]); break;
    case 8: for (size_t i = 0; i < n; ++i) out[i] = cosh(in[i]); break;
    case 9: for (size_t i = 0; i < n; ++i) out[i] = tanh(in[i]); break;
    case 10: for (size_t i = 0; i < n; ++i) out[i] = exp(in[i]); break;
    case 11: for (size_t i = 0; i < n; ++i) out[i] = log(in[i]); break;
    case 12: for (size_t i = 0; i < n; ++i) out[i] = log10(in[i]); break;
    case 13: for (size_t i = 0; i < n; ++i) out[i] = sqrt(in[i]); break;
    case 14: for (size_t i = 0; i < n; ++i) out[i] = fabs(in[i]); break;
    case 15: for (size_t i = 0; i < n; ++i) out[i] = floor(in[i]); break;
    case 16: for (size_t i = 0; i < n; ++i) out[i] = ceil(in[i]); break;
    case 17: for (size_t i = 0; i < n; ++i) out[i] = round(in[i]); break;
    case 18:
      for (size_t i = 0; i < n; ++i)
        out[i] = (isnan(in[i]) ? NAN : (double)((in[i] > 0.0) - (in[i] < 0.0)));
      break;
    default: for (size_t i = 0; i < n; ++i) out[i] = (-in[i]); break;
  }
}

/* Column reductions (ob_c_array_function): kind 1 sum, 2 min, 3 max. */
static void e_reduce(double *out, size_t width, const double *v, size_t input, size_t count, int kind) {
  for (size_t c = 0; c < width; ++c) {
    const double *a = v + input + c*count;
    double value;
    if (kind == 1) {
      value = 0.0;
      for (size_t r = 0; r < count; ++r) value += a[r];
    } else {
      size_t best = 0;
      if (kind == 2) { for (size_t r = 1; r < count; ++r) if (a[r] < a[best]) best = r; }
      else { for (size_t r = 1; r < count; ++r) if (a[r] > a[best]) best = r; }
      value = a[best];
    }
    out[c] = value;
  }
}

static int e_eval(const e_program *p, double time, const double *state, double *v, int side) {
  const int left = side > 0;
  for (size_t pc = 0; pc < p->nops; ++pc) {
    const int *r = p->ops + pc * E_FIELDS;
    double *out = v + r[1];
    const size_t n = (size_t)r[2];
    switch (r[0]) {
      case E_CONST: memcpy(out, p->pool + r[3], n * sizeof(double)); break;
      case E_TIME: out[0] = time; break;
      case E_STEP: {
        const double *q = p->pool + r[3];
        out[0] = (time < q[0] || (left && time == q[0])) ? q[1] : q[2];
        break;
      }
      case E_STATE: memcpy(out, state + r[3], n * sizeof(double)); break;
      case E_COPY: memcpy(out, v + r[3], n * sizeof(double)); break;
      case E_MUL:
        e_multiply(out, r[3] ? v + r[4] : p->pool + r[4], (size_t)r[5], (size_t)r[6],
                   v + r[7], (size_t)r[8], (size_t)r[9]);
        break;
      case E_BINARY: e_binary(out, n, v, r); break;
      case E_UNARY: e_unary(out, n, v + r[4], r[3]); break;
      case E_SAT: {
        const double *in = v + r[3], lower = p->pool[r[4]], upper = p->pool[r[4] + 1];
        for (size_t i = 0; i < n; ++i) {
          const double signal = in[i];
          out[i] = signal < lower ? lower : (signal > upper ? upper : signal);
        }
        break;
      }
      case E_DEADZONE: {
        const double *in = v + r[3], lower = p->pool[r[4]], upper = p->pool[r[4] + 1];
        for (size_t i = 0; i < n; ++i) {
          const double signal = in[i];
          out[i] = signal < lower ? signal - lower : (signal > upper ? signal - upper : 0.0);
        }
        break;
      }
      case E_SWITCH: {
        const double *first = v + r[3], *control = v + r[4], *third = v + r[6];
        const double threshold = p->pool[r[7]];
        if (r[5]) { for (size_t i = 0; i < n; ++i) out[i] = control[0] >= threshold ? first[i] : third[i]; }
        else { for (size_t i = 0; i < n; ++i) out[i] = control[i] >= threshold ? first[i] : third[i]; }
        break;
      }
      default: e_reduce(out, n, v, (size_t)r[4], (size_t)r[5], r[3]); break;
    }
  }
  for (size_t i = 0; i < p->nvalues; ++i) if (!isfinite(v[i])) return OB_NONFINITE;
  return OB_OK;
}

/* ---- fixed-step RK4 (ob_codegen ob_rhs / ob_integrate) ---- */

static int e_rhs(const e_program *p, double time, const double *state, double *dy, int left) {
  double *v = p->rhs_v;
  int status = e_eval(p, time, state, v, left ? 1 : -1);
  if (status != OB_OK) return status;
  memset(dy, 0, p->storage * sizeof(double));
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + 3*c;
    memcpy(dy + e[0], v + e[2], (size_t)e[1] * sizeof(double));
  }
  return OB_OK;
}

static int e_integrate(const e_program *p, double start, double end, double *state) {
  double *k1 = p->k1, *k2 = p->k2, *k3 = p->k3, *k4 = p->k4, *stage = p->stage;
  const size_t count = p->nstates;
  const double h = end - start;
  int status = e_rhs(p, start, state, k1, 0); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h/2.0*k1[i];
  status = e_rhs(p, start + h/2.0, stage, k2, 0); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h/2.0*k2[i];
  status = e_rhs(p, start + h/2.0, stage, k3, 0); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h*k3[i];
  status = e_rhs(p, end, stage, k4, 1); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) state[i] += h/6.0*(k1[i] + 2.0*k2[i] + 2.0*k3[i] + k4[i]);
  return OB_OK;
}

/* ---- Dormand-Prince 5(4) (ob_c_ode_adapter, ob_c_ode45_lines) ---- */

static void e_ode_scatter(const e_program *p, double *state, const double *y) {
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + 3*c;
    memcpy(state + e[0], y + offset, (size_t)e[1] * sizeof(double));
    offset += (size_t)e[1];
  }
}

static void e_ode_gather(const e_program *p, const double *state, double *y) {
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + 3*c;
    memcpy(y + offset, state + e[0], (size_t)e[1] * sizeof(double));
    offset += (size_t)e[1];
  }
}

/* adaptive_rhs: derivatives at (time, y), other states from base. */
static int e_ode_rhs(const e_program *p, double time, double end, const double *base, const double *y, double *dy) {
  double *state = p->ode_state, *v = p->rhs_v;
  memcpy(state, base, p->storage * sizeof(double));
  e_ode_scatter(p, state, y);
  const int left = time >= end;
  if (left) time = end;
  const int status = e_eval(p, time, state, v, left ? 1 : -1);
  if (status != OB_OK) return status;
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + 3*c;
    memcpy(dy + offset, v + e[2], (size_t)e[1] * sizeof(double));
    offset += (size_t)e[1];
  }
  return OB_OK;
}

static double e_ode_eps(double x) {
  int exponent;
  x = fabs(x);
  if (x < DBL_MIN) return 4.9406564584124654e-324;
  frexp(x, &exponent);
  return ldexp(1.0, exponent - 53);
}

/* ob_ode_dot with k[j][i] = k[j*n + i]: stage sums in Octave's BLAS order. */
static double e_ode_dot(const double *k, size_t n, size_t i, const double *w, size_t terms, size_t active) {
  double sum = 0.0;
  size_t j = 0;
  if (active == 2 || active == 3) {
    for (; j + 4 <= terms; j += 4) {
      sum += k[j*n + i]*w[j] + k[(j+1)*n + i]*w[j+1];
      sum += k[(j+2)*n + i]*w[j+2] + k[(j+3)*n + i]*w[j+3];
    }
  }
  for (; j < terms; ++j) sum += k[j*n + i]*w[j];
  return sum;
}

/* AbsRel_norm without NormControl; y == NULL means zeros. */
static double e_ode_norm(const e_program *p, const double *x, const double *x_old, const double *y) {
  double norm = 0.0;
  for (size_t i = 0; i < p->ode_count; ++i) {
    const double scale = fmax(p->abstol, p->reltol * fmax(fabs(x[i]), fabs(x_old[i])));
    const double value = fabs(x[i] - (y ? y[i] : 0.0)) / scale;
    if (i == 0 || value > norm) norm = value;
  }
  return norm;
}

/* ob_adaptive_step (flat: no limited states, no delays, no event search). */
static int e_adaptive_step(const e_program *p, double start, double end, double *state, double *steps) {
  const size_t n = p->ode_count;
  double *x_old = p->ode, *x_new = x_old + n, *x_est = x_new + n, *stage = x_est + n;
  double *k = stage + n, *fsal = k + 7*n, *f0 = fsal + n, *f1 = f0 + n;
  double aa[5], cc[6], ee[7];
  const double *base = state;
  int status;
  const size_t active = n;
  *steps = 0.0;
  e_ode_gather(p, state, x_old);
  const double maxstep = fmin(p->maxstep, end - start);
  /* starting_stepsize (order 5) */
  const double d0 = e_ode_norm(p, x_old, x_old, NULL);
  status = e_ode_rhs(p, start, end, base, x_old, f0);
  if (status != OB_OK) return status;
  const double d1 = e_ode_norm(p, f0, f0, NULL);
  const double h0 = (d0 < 1e-5 || d1 < 1e-5) ? 1e-6 : 0.01 * (d0 / d1);
  for (size_t i = 0; i < n; ++i) stage[i] = x_old[i] + h0 * f0[i];
  status = e_ode_rhs(p, start + h0, end, base, stage, f1);
  if (status != OB_OK) return status;
  for (size_t i = 0; i < n; ++i) f1[i] = f1[i] - f0[i];
  const double d2 = (1.0 / h0) * e_ode_norm(p, f1, f1, NULL);
  const double d12 = fmax(d1, d2);
  const double h1 = d12 <= 1e-15 ? fmax(1e-6, h0 * 1e-3) : pow(1e-2 / d12, 1.0 / 6.0);
  /* integrate_adaptive */
  double dt = fmin(fmin(100.0 * h0, h1), maxstep);
  double t_old = start, last = start, comp = 0.0;
  const double fac = pow(0.38, 1.0 / 6.0);
  int have_k = 0;
  size_t reject = 0;
  while (t_old < end) {
    const double kahan = dt - comp;
    const double t_new = t_old + kahan;
    comp = (t_new - t_old) - kahan;
    /* FSAL: the last stage of the last accepted step (k_vals in Octave). */
    if (have_k) memcpy(k, fsal, n * sizeof(double));
    else {
      status = e_ode_rhs(p, t_old, end, base, x_old, k);
      if (status != OB_OK) return status;
    }
    for (size_t s = 1; s < 6; ++s) {
      for (size_t j = 0; j < s; ++j) aa[j] = dt * ob_ode_a[s][j];
      if (s == 1) for (size_t i = 0; i < n; ++i) stage[i] = x_old[i] + k[i]*aa[0];
      else for (size_t i = 0; i < n; ++i) stage[i] = x_old[i] + e_ode_dot(k, n, i, aa, s, active);
      status = e_ode_rhs(p, t_old + dt * ob_ode_b[s], end, base, stage, k + s*n);
      if (status != OB_OK) return status;
    }
    for (size_t j = 0; j < 6; ++j) cc[j] = dt * ob_ode_c[j];
    for (size_t i = 0; i < n; ++i) x_new[i] = x_old[i] + e_ode_dot(k, n, i, cc, 6, active);
    status = e_ode_rhs(p, t_new, end, base, x_new, k + 6*n);
    if (status != OB_OK) return status;
    for (size_t j = 0; j < 7; ++j) ee[j] = dt * ob_ode_e[j];
    for (size_t i = 0; i < n; ++i) x_est[i] = x_old[i] + e_ode_dot(k, n, i, ee, 7, active);
    double err = e_ode_norm(p, x_new, x_old, x_est);
    if (err <= 1.0) {
      reject = 0;
      *steps += 1.0;
      last = t_new;
      t_old = t_new;
      memcpy(x_old, x_new, n * sizeof(double));
      memcpy(fsal, k + 6*n, n * sizeof(double));
      have_k = 1;
    } else if (++reject >= 5000) {
      return OB_STEP_FAILED;
    }
    err += DBL_EPSILON;
    dt *= fmin(1.5, fmax(0.8, fac * pow(1.0 / err, 1.0 / 6.0)));
    dt = fmin(fabs(dt), maxstep);
    if (!(fabs(dt) > e_ode_eps(last))) break;
    dt = fmin(fabs(dt), fabs(end - t_old));
  }
  /* adaptive_segment: the last accepted time must be the segment end. */
  const double tolerance = 8.0 * DBL_EPSILON * fmax(DBL_MIN, fmax(fabs(start), fabs(end)));
  if (*steps < 1.0 || !isfinite(last) || last <= start || fabs(last - end) > tolerance) return OB_STEP_FAILED;
  for (size_t i = 0; i < n; ++i) if (!isfinite(x_old[i])) return OB_STEP_FAILED;
  e_ode_scatter(p, state, x_old);
  return OB_OK;
}

/* ---- schedule (ob_c_schedule_lines ob_process_hits; ob_codegen init and step) ---- */

static void e_copy(const e_program *p, e_model *to, const e_model *from) {
  memcpy(to->state, from->state, p->storage * sizeof(double));
  memcpy(to->value, from->value, p->nvalues * sizeof(double));
  to->time = from->time; to->start_time = from->start_time;
  to->integration_steps = from->integration_steps; to->initialized = from->initialized;
}

static int e_process_hits(const e_program *p, e_model *m, double time) {
  int status = e_eval(p, time, m->state, m->value, 0);
  if (status != OB_OK) return status;
  m->time = time;
  return OB_OK;
}

static int e_outputs(const e_program *p, e_model *m) {
  if (!m->initialized || !isfinite(m->time)) return OB_BAD_ARGUMENT;
  int status = e_eval(p, m->time, m->state, p->out_v, 0);
  if (status == OB_OK) memcpy(m->value, p->out_v, p->nvalues * sizeof(double));
  return status;
}

static int e_init(const e_program *p, e_model *model, e_model *work, double start_time) {
  if (!isfinite(start_time)) return OB_BAD_ARGUMENT;
  memset(work->state, 0, p->storage * sizeof(double));
  memset(work->value, 0, p->nvalues * sizeof(double));
  work->integration_steps = 0.0;
  work->time = start_time; work->start_time = start_time; work->initialized = 1;
  for (size_t s = 0; s < p->ninit; ++s) {
    const int *e = p->init + 3*s;
    memcpy(work->state + e[0], p->pool + e[2], (size_t)e[1] * sizeof(double));
  }
  int status = e_process_hits(p, work, start_time);
  if (status == OB_OK) e_copy(p, model, work);
  return status;
}

static int e_step(const e_program *p, e_model *model, e_model *work, double next_time) {
  if (!model->initialized || !isfinite(next_time) || next_time <= model->time)
    return OB_BAD_ARGUMENT;
  const double dt = next_time - model->time;
  if (!isfinite(dt)) return OB_BAD_ARGUMENT;
  e_copy(p, work, model);
  int status = e_outputs(p, work);
  if (status != OB_OK) return status;
  double start = work->time;
  while (start < next_time) {
    double end = next_time;
    const double scheduled_end = end;
    if (p->ncont) {
      for (size_t s = 0; s < p->nsteps; ++s) {
        const double event = p->steps[s];
        if (event > start && event < end) end = event;
      }
      if (p->solver == 1) {
        double accepted;
        status = e_adaptive_step(p, start, end, work->state, &accepted);
        if (status != OB_OK) return status;
        work->integration_steps += accepted;
      } else {
        status = e_integrate(p, start, end, work->state);
        if (status != OB_OK) return status;
        work->integration_steps += 1.0;
      }
    }
    if (!isfinite(end) || end <= start) return OB_BAD_ARGUMENT;
    if (end == scheduled_end) {
      status = e_process_hits(p, work, end);
      if (status != OB_OK) return status;
    } else { work->time = end; }
    start = end;
  }
  e_copy(p, model, work);
  return OB_OK;
}

/* ---- run on a worker thread (the gateway's ob_accel_run and launch) ---- */

typedef struct {
  const e_program *program;
  e_model *model, *work;
  const double *times; size_t count;
  double *values;
  double steps; int status; size_t failed;
} ob_accel_job;

static void ob_accel_run(ob_accel_job *job) {
  const e_program *p = job->program;
  e_model *model = job->model;
  job->failed = 0; job->steps = 0.0;
  job->status = e_init(p, model, job->work, job->times[0]);
  for (size_t s = 0; s < job->count; ++s) {
    if (s) job->status = e_step(p, model, job->work, job->times[s]);
    if (job->status != OB_OK) { job->failed = s + 1; break; }
    memcpy(job->values + s*p->nvalues, model->value, p->nvalues*sizeof(double));
  }
  job->steps = model->integration_steps;
}
#if defined(_WIN32)
static DWORD WINAPI ob_accel_thread(LPVOID job) { ob_accel_run((ob_accel_job *)job); return 0; }
#elif defined(OB_ACCEL_PTHREAD)
static void *ob_accel_thread(void *job) { ob_accel_run((ob_accel_job *)job); return NULL; }
#endif
/* The gateway's reservation without its context term: the engine keeps
   no context or value arrays on the stack. */
static const size_t ob_accel_stack = ((size_t)64 << 20);
static int ob_accel_launch(ob_accel_job *job) {
#if defined(_WIN32)
  HANDLE thread = CreateThread(NULL, ob_accel_stack, ob_accel_thread, job, STACK_SIZE_PARAM_IS_A_RESERVATION, NULL);
  if (!thread) return 0;
  WaitForSingleObject(thread, INFINITE);
  CloseHandle(thread);
  return 1;
#elif defined(OB_ACCEL_PTHREAD)
  pthread_attr_t attr; pthread_t thread; int ok = 0;
  if (pthread_attr_init(&attr)) return 0;
  if (!pthread_attr_setstacksize(&attr, ob_accel_stack) && !pthread_create(&thread, &attr, ob_accel_thread, job)) {
    pthread_join(thread, NULL); ok = 1;
  }
  pthread_attr_destroy(&attr);
  return ok;
#else
  ob_accel_run(job); return 1;
#endif
}

/* ---- program loader and validator (Octave's thread, before any run) ---- */

static void e_fail(const char *what) {
  mexErrMsgIdAndTxt("octave_blocks:accelerate_engine_program", "ob_engine: invalid program: %s", what);
}

static void e_fail_at(const char *table, size_t index, const char *what) {
  char text[200];
  snprintf(text, sizeof(text), "%s entry %lu: %s", table, (unsigned long)(index + 1), what);
  e_fail(text);
}

static const mxArray *e_field(const mxArray *s, const char *name, mxClassID type, size_t rows) {
  char text[120];
  const mxArray *f = mxGetField(s, 0, name);
  if (!f) {
    snprintf(text, sizeof(text), "field %s is missing", name);
    e_fail(text);
  }
  if (mxGetClassID(f) != type || mxIsComplex(f) || mxIsSparse(f) || mxGetNumberOfDimensions(f) != 2) {
    snprintf(text, sizeof(text), "field %s must be a real full %s matrix", name,
             type == mxINT32_CLASS ? "int32" : "double");
    e_fail(text);
  }
  if (rows && mxGetNumberOfElements(f) && mxGetM(f) != rows) {
    snprintf(text, sizeof(text), "field %s must have %lu rows", name, (unsigned long)rows);
    e_fail(text);
  }
  return f;
}

/* offset and count nonnegative and [offset, offset + count) inside [0, limit). */
static int e_range(long long offset, long long count, long long limit) {
  return offset >= 0 && count >= 0 && offset <= limit && count <= limit - offset;
}

/* A source range of the values: 0 when it is inside them and already
   computed, 1 when it is outside, 2 when part of it is not computed yet. */
static int e_source(const unsigned char *written, long long offset, long long count, long long limit) {
  if (!e_range(offset, count, limit)) return 1;
  for (long long i = 0; i < count; ++i) if (!written[offset + i]) return 2;
  return 0;
}

static void e_need_source(const unsigned char *written, long long offset, long long count,
                          long long limit, size_t pc) {
  const int check = e_source(written, offset, count, limit);
  if (check == 1) e_fail_at("op", pc, "source outside the values");
  if (check == 2) e_fail_at("op", pc, "reads a value before it is computed");
}

static void e_validate_op(const e_program *p, const int *r, size_t pc, unsigned char *written) {
  const long long nv = (long long)p->nvalues, npool = (long long)p->npool;
  const long long dst = r[1], n = r[2];
  int used = 3;
  if (n < 1) e_fail_at("op", pc, "count must be positive");
  if (!e_range(dst, n, nv)) e_fail_at("op", pc, "destination outside the values");
  switch (r[0]) {
    case E_CONST:
      used = 4;
      if (!e_range(r[3], n, npool)) e_fail_at("op", pc, "constant outside the pool");
      break;
    case E_TIME:
      if (n != 1) e_fail_at("op", pc, "Time needs count 1");
      break;
    case E_STEP:
      used = 4;
      if (n != 1) e_fail_at("op", pc, "Step needs count 1");
      if (!e_range(r[3], 3, npool)) e_fail_at("op", pc, "Step parameters outside the pool");
      break;
    case E_STATE:
      used = 4;
      if (!e_range(r[3], n, (long long)p->nstates)) e_fail_at("op", pc, "state outside the states");
      break;
    case E_COPY:
      used = 4;
      e_need_source(written, r[3], n, nv, pc);
      break;
    case E_MUL: {
      const long long ar = r[5], ac = r[6], br = r[8], bc = r[9];
      used = 10;
      if (ar < 1 || ac < 1 || br < 1 || bc < 1) e_fail_at("op", pc, "matrix sizes must be positive");
      if (!(ar * ac == 1 || br * bc == 1 || ac == br)) e_fail_at("op", pc, "incompatible matrix product");
      const long long product = ar * ac == 1 ? br * bc : (br * bc == 1 ? ar * ac : ar * bc);
      if (n != product) e_fail_at("op", pc, "count does not match the matrix product");
      if (r[3] == 0) {
        if (!e_range(r[4], ar * ac, npool)) e_fail_at("op", pc, "factor outside the pool");
      } else if (r[3] == 1) {
        e_need_source(written, r[4], ar * ac, nv, pc);
      } else {
        e_fail_at("op", pc, "unknown factor space");
      }
      e_need_source(written, r[7], br * bc, nv, pc);
      break;
    }
    case E_BINARY: {
      const long long rows = r[4];
      used = 9;
      if (r[3] < 1 || r[3] > 9) e_fail_at("op", pc, "unknown binary function");
      if (rows < 1 || n % rows != 0) e_fail_at("op", pc, "rows must divide the count");
      for (int input = 0; input < 2; ++input) {
        const long long offset = r[5 + 2*input], mode = r[6 + 2*input];
        if (mode < 0 || mode > 3) e_fail_at("op", pc, "unknown input mode");
        const long long width = mode == 0 ? n : (mode == 1 ? 1 : (mode == 2 ? rows : n / rows));
        e_need_source(written, offset, width, nv, pc);
      }
      break;
    }
    case E_UNARY:
      used = 5;
      if (r[3] < 1 || r[3] > 19) e_fail_at("op", pc, "unknown unary function");
      e_need_source(written, r[4], n, nv, pc);
      break;
    case E_SAT:
    case E_DEADZONE:
      used = 5;
      e_need_source(written, r[3], n, nv, pc);
      if (!e_range(r[4], 2, npool)) e_fail_at("op", pc, "limits outside the pool");
      break;
    case E_SWITCH:
      used = 8;
      if (r[5] != 0 && r[5] != 1) e_fail_at("op", pc, "unknown control mode");
      e_need_source(written, r[3], n, nv, pc);
      e_need_source(written, r[4], r[5] ? 1 : n, nv, pc);
      e_need_source(written, r[6], n, nv, pc);
      if (!e_range(r[7], 1, npool)) e_fail_at("op", pc, "threshold outside the pool");
      break;
    case E_REDUCE: {
      const long long count = r[5];
      used = 6;
      if (r[3] < 1 || r[3] > 3) e_fail_at("op", pc, "unknown reduction");
      if (count < 1 || count > nv) e_fail_at("op", pc, "reduction length outside the values");
      e_need_source(written, r[4], n * count, nv, pc);
      break;
    }
    default:
      e_fail_at("op", pc, "unknown opcode");
  }
  for (int k = used; k < E_FIELDS; ++k) if (r[k] != 0) e_fail_at("op", pc, "unused field is not 0");
  for (long long i = 0; i < n; ++i) if (written[dst + i]) e_fail_at("op", pc, "value written twice");
  memset(written + dst, 1, (size_t)n);
}

/* Disjoint state ranges that cover [0, state_count) exactly. */
static void e_validate_states(const e_program *p, const int *table, size_t entries, const char *name,
                              long long limit, int pool_source) {
  unsigned char *covered = (unsigned char *)mxCalloc(p->storage, 1);
  long long total = 0;
  for (size_t c = 0; c < entries; ++c) {
    const int *e = table + 3*c;
    if (e[1] < 1) e_fail_at(name, c, "count must be positive");
    if (!e_range(e[0], e[1], (long long)p->nstates)) e_fail_at(name, c, "state outside the states");
    for (long long i = 0; i < e[1]; ++i) if (covered[e[0] + i]) e_fail_at(name, c, "states overlap");
    memset(covered + e[0], 1, (size_t)e[1]);
    total += e[1];
    if (!e_range(e[2], e[1], limit))
      e_fail_at(name, c, pool_source ? "initial value outside the pool" : "input outside the values");
  }
  if (total != (long long)p->nstates) {
    char text[120];
    snprintf(text, sizeof(text), "%s does not cover every state", name);
    e_fail(text);
  }
  mxFree(covered);
}

static void e_load(e_program *p, const mxArray *s) {
  if (!mxIsStruct(s) || mxGetNumberOfElements(s) != 1) e_fail("expected a scalar struct");
  const mxArray *header = e_field(s, "header", mxINT32_CLASS, 0);
  const mxArray *ops = e_field(s, "ops", mxINT32_CLASS, E_FIELDS);
  const mxArray *pool = e_field(s, "pool", mxDOUBLE_CLASS, 0);
  const mxArray *init = e_field(s, "init", mxINT32_CLASS, 3);
  const mxArray *cont = e_field(s, "cont", mxINT32_CLASS, 3);
  const mxArray *steps = e_field(s, "steps", mxDOUBLE_CLASS, 0);
  const mxArray *ode = e_field(s, "ode", mxDOUBLE_CLASS, 0);
  if (mxGetNumberOfElements(header) != 4) e_fail("header needs 4 elements");
  if (mxGetNumberOfElements(steps) && mxGetM(steps) != 1) e_fail("steps must be a row");
  if (mxGetNumberOfElements(ode) != 3) e_fail("ode needs 3 elements");
  const int *h = (const int *)mxGetData(header);
  if (h[0] != E_FORMAT) e_fail("unknown format");
  if (h[1] != 0 && h[1] != 1) e_fail("unknown solver");
  if (h[2] < 1 || h[2] > E_VALUE_LIMIT) e_fail("value count outside 1..2^27");
  if (h[3] < 0 || h[3] > h[2]) e_fail("state count outside 0..value count");
  p->solver = h[1];
  p->nvalues = (size_t)h[2]; p->nstates = (size_t)h[3];
  p->storage = p->nstates ? p->nstates : 1;
  p->ops = (const int *)mxGetData(ops); p->nops = mxGetNumberOfElements(ops) / E_FIELDS;
  p->pool = mxGetPr(pool); p->npool = mxGetNumberOfElements(pool);
  p->init = (const int *)mxGetData(init); p->ninit = mxGetNumberOfElements(init) / 3;
  p->cont = (const int *)mxGetData(cont); p->ncont = mxGetNumberOfElements(cont) / 3;
  p->steps = mxGetPr(steps); p->nsteps = mxGetNumberOfElements(steps);
  const double *o = mxGetPr(ode);
  p->reltol = o[0]; p->abstol = o[1]; p->maxstep = o[2];
  if (!isfinite(p->reltol) || !(p->reltol > 0.0)) e_fail("reltol must be finite and positive");
  if (!isfinite(p->abstol) || !(p->abstol > 0.0)) e_fail("abstol must be finite and positive");
  if (!(p->maxstep > 0.0)) e_fail("maxstep must be positive");
  for (size_t k = 0; k < p->nsteps; ++k) if (!isfinite(p->steps[k])) e_fail_at("steps", k, "not finite");
  /* Single assignment in execution order: every op writes values nobody
     wrote before and reads only values already computed. */
  unsigned char *written = (unsigned char *)mxCalloc(p->nvalues, 1);
  for (size_t pc = 0; pc < p->nops; ++pc) e_validate_op(p, p->ops + pc * E_FIELDS, pc, written);
  for (size_t i = 0; i < p->nvalues; ++i) if (!written[i]) e_fail("value never computed");
  mxFree(written);
  e_validate_states(p, p->init, p->ninit, "init", (long long)p->npool, 1);
  e_validate_states(p, p->cont, p->ncont, "cont", (long long)p->nvalues, 0);
  p->ode_count = p->nstates;
  /* Scratch arena: rhs_v out_v, k1 k2 k3 k4 stage ode_state, and the ode45
     buffers x_old x_new x_est stage k[7] fsal f0 f1. */
  const size_t nn = p->ode_count ? p->ode_count : 1;
  double *arena = (double *)mxCalloc(2*p->nvalues + 6*p->storage + 14*nn, sizeof(double));
  p->rhs_v = arena; p->out_v = p->rhs_v + p->nvalues;
  p->k1 = p->out_v + p->nvalues; p->k2 = p->k1 + p->storage; p->k3 = p->k2 + p->storage;
  p->k4 = p->k3 + p->storage; p->stage = p->k4 + p->storage; p->ode_state = p->stage + p->storage;
  p->ode = p->ode_state + p->storage;
}

void mexFunction(int nlhs, mxArray *plhs[], int nrhs, const mxArray *prhs[]) {
  const int outputs = nlhs > 1 ? nlhs : 1;
  if (nrhs != 2)
    mexErrMsgIdAndTxt("octave_blocks:accelerate", "expected a program and a nonempty real double time vector");
  e_program p;
  memset(&p, 0, sizeof(p));
  e_load(&p, prhs[0]);
  if (!mxIsDouble(prhs[1]) || mxIsComplex(prhs[1]) || mxIsSparse(prhs[1])
      || mxGetNumberOfElements(prhs[1]) == 0)
    mexErrMsgIdAndTxt("octave_blocks:accelerate", "expected a nonempty real double time vector");
  const size_t count = mxGetNumberOfElements(prhs[1]);
  mxArray *results[8];
  results[0] = mxCreateDoubleMatrix(p.nvalues, count, mxREAL);
  results[1] = mxCreateDoubleMatrix(0, count, mxREAL);
  e_model model, work;
  double *buffers = (double *)mxCalloc(2 * (p.storage + p.nvalues), sizeof(double));
  memset(&model, 0, sizeof(model)); memset(&work, 0, sizeof(work));
  model.state = buffers; model.value = model.state + p.storage;
  work.state = model.value + p.nvalues; work.value = work.state + p.storage;
  ob_accel_job job;
  job.program = &p; job.model = &model; job.work = &work;
  job.times = mxGetPr(prhs[1]); job.count = count;
  job.values = mxGetPr(results[0]);
  job.status = OB_OK; job.failed = 0; job.steps = 0.0;
  if (!ob_accel_launch(&job)) { job.status = -1; job.failed = 1; }
  mxFree(buffers);
  mxFree(p.rhs_v);
  results[2] = mxCreateDoubleScalar((double)job.status);
  results[3] = mxCreateDoubleScalar((double)job.failed);
  results[4] = mxCreateDoubleScalar(job.steps);
  results[5] = mxCreateString("");
  results[6] = mxCreateDoubleScalar(0.0);
  results[7] = mxCreateDoubleMatrix(0, 5, mxREAL);
  /* Octave provides only max (nlhs, 1) output slots. */
  for (int k = 0; k < 8; ++k) {
    if (k < outputs) plhs[k] = results[k];
    else mxDestroyArray(results[k]);
  }
}
/* OB_ENGINE_SOURCE_END */
%}
