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
/* Octave Blocks precompiled engine (accelerate = 'engine'), program format 2.
 *
 *   [values, ticks, status, failed, steps, message, call, log] = ob_engine_<key> (program, t)
 *
 * program is the code struct that ob_engine_program builds (int32 tables
 * hold one record per column):
 *   header      int32 [format solver value_count state_count block_count]
 *               (solver 0 rk4, 1 ode45)
 *   ops         int32 10 x op_count records in execution order (see e_eval)
 *   pool        double constants (Constant and Gain values, Step,
 *               Saturation, Dead Zone and Switch parameters, Limited
 *               Integrator bounds, initial states, input tables)
 *   init        int32 3 x n {state offset, count, pool offset}: initial
 *               states (stateful blocks in id order)
 *   cont        int32 8 x n {state offset, count, value offset of the input,
 *               value offset of the output, limited, level, reset index,
 *               bounds pool offset}: continuous states (Integrators and
 *               Limited Integrators in id order)
 *   steps       double Step switching times (block id order)
 *   ode         double [reltol abstol maxstep] (ode45; ignored by rk4)
 *   clocks      int32 5 x e {block, kind, state offset, count, source value
 *               offset}: blocks with a positive sample period in id order
 *               (kind 0 Unit Delay, 1 Discrete Integrator, 2 Rate Transition)
 *   clock_times double 2 x e {period, offset}
 *   close       double min (periods) / 16 (empty without clocks)
 *   inherited   int32 5 x m {block, kind, state offset, count, source value
 *               offset}: Unit Delays and Discrete Integrators with period 0
 *   holds       int32 2 x h {block, major}: Rate Transitions with period 0
 *   resets      int32 5 x r {signal value offset, mode, state offset, count,
 *               initial pool offset}: resettable Limited Integrators (mode 1
 *               rising, 2 falling, 3 either, 4 level, 5 level hold)
 *   inputs      int32 8 x q {times pool offset, rows, values pool offset,
 *               components, linear, zero_after, repeat, step pool offset}:
 *               root input tables in port order (values row-major, one row
 *               per knot; step pool offset -1 unless repeat); the ports'
 *               values follow each other in the eval's input buffer
 * The outputs are those of the per-model accelerator gateway: values
 * (value_count x numel (t)), ticks (clock count x numel (t): the tick
 * counters of the clocks after each sample), status (0, 1, 2, 3 or 7; -1
 * without a worker thread), failed (one-based sample of a failure, 0 on
 * success), steps (integration steps), message (''), call (0) and log
 * (0 x 5).
 *
 * Every routine below mirrors the C that ob_codegen, ob_c_input_lines,
 * ob_c_schedule_lines, ob_c_major_step, ob_c_ode45_lines and ob_c_ode_adapter
 * emit for the flat path, operation by operation and in the same order; the
 * emitted compile-time sizes and constants are program fields here.  Built with
 * ob_accelerate's flags (-O2 -ffp-contract=off), every floating-point
 * operation then rounds as in the per-model MEX file.  The gateway stops at
 * the first failed step, so the engine advances its one context in place
 * (the per-model C works on a copy and commits it only on success: the
 * same values whenever it succeeds).  The simulation runs on a new worker
 * thread exactly like the gateway's (same floating-point environment); the
 * program is validated, and every buffer and output allocated, on Octave's
 * thread before it starts.  A program that fails validation raises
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

enum { OB_OK = 0, OB_BAD_ARGUMENT = 1, OB_NONFINITE = 2, OB_INPUT_ERROR = 3, OB_STEP_FAILED = 7 };
enum { E_FORMAT = 2, E_FIELDS = 10, E_VALUE_LIMIT = 134217728 };
enum { E_CONST = 1, E_TIME = 2, E_STEP = 3, E_STATE = 4, E_COPY = 5, E_MUL = 6, E_BINARY = 7,
       E_UNARY = 8, E_SAT = 9, E_DEADZONE = 10, E_SWITCH = 11, E_REDUCE = 12, E_RATE = 13,
       E_LIMITED = 14, E_INPUT = 15 };
/* Rows of the int32 tables. */
enum { E_INIT_ROWS = 3, E_CONT_ROWS = 8, E_CLOCK_ROWS = 5, E_HOLD_ROWS = 2, E_RESET_ROWS = 5,
       E_INPUT_ROWS = 8 };
/* Clock and inherited kinds; reset modes. */
enum { E_UNIT_DELAY = 0, E_DISCRETE_INTEGRATOR = 1, E_RATE_TRANSITION = 2 };
enum { E_RISING = 1, E_FALLING = 2, E_EITHER = 3, E_LEVEL = 4, E_LEVEL_HOLD = 5 };

/* The per-model ode45 kernel's Butcher tables, spliced from ob_c_ode45_lines. */
/* OB_ENGINE_ODE45_TABLES */

typedef struct {
  const int *ops; size_t nops;
  const double *pool; size_t npool;
  const int *cont; size_t ncont;
  const int *init; size_t ninit;
  const double *steps; size_t nsteps;
  const int *clocks; const double *clock_times; size_t nclocks;
  const int *inherited; size_t ninherited;
  const int *holds; size_t nholds;
  const int *resets; size_t nresets;
  const int *inputs; size_t ninputs, input_count;
  double close;
  size_t nvalues, nstates, storage, nblocks, ode_count;
  int solver, limited, major;
  double reltol, abstol, maxstep;
  /* Scratch for the emitted code's stack arrays, one arena per call
     (input: ob_eval's input[OB_INPUT_STORAGE]). */
  double *rhs_v, *out_v, *probe_v, *probe_state, *k1, *k2, *k3, *k4, *stage, *ode_state, *ode, *input;
  unsigned char *hit, *saturated;
} e_program;

/* ob_model: the context fields of the flat subset (heap arrays). */
typedef struct {
  double *state, *pending, *tick, *value, *reset_memory;
  unsigned char *pending_valid, *reset_valid;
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

/* ---- root input tables (ob_c_input_lines, the static-table branch) ---- */

/* ob_repeat_tick, verbatim. */
static double ob_repeat_tick(double time, double first, double step, int left) {
  double tick = round((time-first)/step);
  const double hit = first + tick*step;
  const double scale = fmax(DBL_MIN,fmax(fabs(first),fmax(fabs(time),fabs(hit))));
  const double slack = fmin(step/16.0, 8.0*DBL_EPSILON*scale);
  if (tick > 0.0 && (hit-time > slack || (left && fabs(hit-time) <= slack))) tick -= 1.0;
  return tick;
}
/* Search rows-1 adjacent intervals, never the final knot as a pair. */
static int ob_input_interval_compare(const void *key, const void *element) {
  const double time = *(const double *)key;
  const double *interval = (const double *)element;
  return time < interval[0] ? -1 : (time >= interval[1] ? 1 : 0);
}
/* First knot strictly after time; rows is the no-later-knot sentinel. */
static size_t ob_input_upper_bound(const double *times, size_t rows, double time) {
  if (rows == 0 || !(time >= times[0])) return 0;
  if (rows < 2 || time >= times[rows-1]) return rows;
  const double *interval = (const double *)bsearch(&time, times, rows-1,
      sizeof(*times), ob_input_interval_compare);
  return interval ? (size_t)(interval-times)+1 : 0;
}
static void ob_sample_input(const double *times, const double *samples, size_t rows,
                            size_t components, int linear, double time, int left, double *out) {
  const size_t upper = ob_input_upper_bound(times, rows, time);
  size_t row = upper ? upper - 1 : 0;
  if (left && time == times[row]) {
    while (row > 0 && times[row-1] == time) --row;
    if (!linear && row > 0) --row;
  }
  if (!linear || time <= times[row] || row + 1 == rows) {
    memcpy(out, samples + row*components, components*sizeof(double));
  } else {
    const double weight = (time - times[row])/(times[row + 1] - times[row]);
    for (size_t i = 0; i < components; ++i)
      out[i] = (1.0-weight)*samples[row*components + i] + weight*samples[(row+1)*components + i];
  }
}
/* ob_read_inputs without an input provider (unreachable from
   ob_accelerate: the gateway always calls ob_model_init).  side: 1
   incoming limit, 0 exact output, -1 outgoing flow.  Each port's emitted
   statement, with its table, sizes and flags from the program. */
static int e_read_inputs(const e_program *p, double time, int side, double *values) {
  const int left = side > 0;
  size_t offset = 0;
  for (size_t port = 0; port < p->ninputs; ++port) {
    const int *e = p->inputs + E_INPUT_ROWS*port;
    const double *times = p->pool + e[0], *samples = p->pool + e[2];
    const size_t rows = (size_t)e[1], components = (size_t)e[3];
    if (e[6]) {
      const double first = times[0], step = p->pool[e[7]];
      double tick = time < first ? 0.0 : ob_repeat_tick(time, first, step, left);
      if (!isfinite(tick) || tick < 0.0 || tick > 9007199254740991.0) return OB_INPUT_ERROR;
      const size_t row = (size_t)fmod(tick, (double)rows);
      ob_sample_input(times, samples, rows, components, 0, times[row], 0, values + offset);
    } else if (e[5] && (time > times[rows-1] || (side < 0 && time == times[rows-1]))) {
      memset(values + offset, 0, components * sizeof(double));
    } else {
      ob_sample_input(times, samples, rows, components, e[4], time, left, values + offset);
    }
    offset += components;
  }
  for (size_t i = 0; i < p->input_count; ++i) if (!isfinite(values[i])) return OB_NONFINITE;
  return OB_OK;
}
/* ob_next_input_boundary without an input provider. */
static int e_next_input_boundary(const e_program *p, double after, double *before) {
  double event = *before;
  for (size_t port = 0; port < p->ninputs; ++port) {
    const int *e = p->inputs + E_INPUT_ROWS*port;
    const double *times = p->pool + e[0];
    const size_t rows = (size_t)e[1];
    if (e[6]) {
      const double first = times[0], step = p->pool[e[7]];
      double next = first;
      if (after >= first) next += (ob_repeat_tick(after, first, step, 0)+1.0)*step;
      if (!(next > after)) return OB_INPUT_ERROR;
      if (next < event) event = next;
    } else {
      const size_t i = ob_input_upper_bound(times, rows, after);
      if (i < rows && times[i] < event) event = times[i];
    }
  }
  *before = event;
  return OB_OK;
}

/* ob_eval: hit (NULL outside accepted hits) and sampled_state as emitted;
   the root inputs are read once, before the blocks. */
static int e_eval(const e_program *p, double time, const double *state, double *v, int side,
                  const unsigned char *hit, double *sampled_state) {
  const int left = side > 0;
  if (p->ninputs) {
    int input_status = e_read_inputs(p, time, side, p->input);
    if (input_status != OB_OK) return input_status;
  }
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
      case E_REDUCE: e_reduce(out, n, v, (size_t)r[4], (size_t)r[5], r[3]); break;
      case E_RATE:
        /* Rate Transition: sample the input at its hits, else hold. */
        if (hit && hit[r[3]]) {
          memcpy(sampled_state + r[4], v + r[5], n*sizeof(double));
          memcpy(out, v + r[5], n*sizeof(double));
        } else {
          memcpy(out, state + r[4], n*sizeof(double));
        }
        break;
      case E_INPUT: memcpy(out, p->input + r[3], n * sizeof(double)); break;
      default: {
        /* E_LIMITED: Octave min (max (x, lower), upper), ties and zeros included. */
        const double *s = state + r[3], *lo = p->pool + r[4], *hi = lo + n;
        for (size_t i = 0; i < n; ++i) {
          const double clipped = s[i] >= lo[i] ? s[i] : lo[i];
          out[i] = clipped <= hi[i] ? clipped : hi[i];
        }
        break;
      }
    }
  }
  for (size_t i = 0; i < p->nvalues; ++i) if (!isfinite(v[i])) return OB_NONFINITE;
  return OB_OK;
}

/* Bounds of a limited continuous entry (lo%d, hi%d). */
static const double *e_lower(const e_program *p, const int *e) { return p->pool + e[7]; }
static const double *e_upper(const e_program *p, const int *e) { return p->pool + e[7] + e[1]; }
/* The reset signal's value offset of a level-reset entry. */
static size_t e_reset_signal(const e_program *p, const int *e) {
  return (size_t)p->resets[E_RESET_ROWS * e[6]];
}

/* ---- fixed-step RK4 (ob_codegen ob_rhs / ob_integrate) ---- */

static int e_rhs(const e_program *p, double time, const double *state, double *dy, int left) {
  double *v = p->rhs_v;
  int status = e_eval(p, time, state, v, left ? 1 : -1, NULL, NULL);
  if (status != OB_OK) return status;
  memset(dy, 0, p->storage * sizeof(double));
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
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

/* ---- RK4 with Limited Integrators (ob_codegen limited_integrate_lines) ---- */

/* ob_derivatives: continuous entries in id order. */
static void e_derivatives(const e_program *p, const double *v, const unsigned char *saturated, double *dy) {
  memset(dy, 0, p->storage * sizeof(double));
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    const size_t o = (size_t)e[0], n = (size_t)e[1];
    if (!e[4]) {
      memcpy(dy + o, v + e[2], n * sizeof(double));
      continue;
    }
    for (size_t i = 0; i < n; ++i) {
      const double rate = v[e[2] + i];
      dy[o + i] = ((saturated[o + i] & 1u) && rate > 0.0) || ((saturated[o + i] & 2u) && rate < 0.0) ? 0.0 : rate;
    }
    if (e[5]) {
      if (v[e_reset_signal(p, e)] != 0.0)
        for (size_t i = 0; i < n; ++i) dy[o + i] = 0.0;
    }
  }
}

static int e_rhs_limited(const e_program *p, double time, const double *state, double *dy, int left,
                         const unsigned char *saturated) {
  double *v = p->rhs_v;
  int status = e_eval(p, time, state, v, left ? 1 : -1, NULL, NULL);
  if (status != OB_OK) return status;
  e_derivatives(p, v, saturated, dy);
  return OB_OK;
}

static int e_integrate_limited(const e_program *p, double start, double end, double *state) {
  double *k1 = p->k1, *k2 = p->k2, *k3 = p->k3, *k4 = p->k4, *stage = p->stage;
  unsigned char *saturated = p->saturated;
  const size_t count = p->nstates;
  memset(saturated, 0, p->storage);
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    if (!e[4]) continue;
    const size_t o = (size_t)e[0], n = (size_t)e[1];
    const double *lo = e_lower(p, e), *hi = e_upper(p, e);
    for (size_t i = 0; i < n; ++i)
      saturated[o + i] = (unsigned char)((state[o + i] >= hi[i] ? 1u : 0u) | (state[o + i] <= lo[i] ? 2u : 0u));
  }
  const double h = end - start;
  int status = OB_OK;
  status = e_rhs_limited(p, start, state, k1, 0, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h/2.0*k1[i];
  status = e_rhs_limited(p, start + h/2.0, stage, k2, 0, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h/2.0*k2[i];
  status = e_rhs_limited(p, start + h/2.0, stage, k3, 0, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h*k3[i];
  status = e_rhs_limited(p, end, stage, k4, 1, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) state[i] += h/6.0*(k1[i] + 2.0*k2[i] + 2.0*k3[i] + k4[i]);
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    if (!e[4]) continue;
    const size_t o = (size_t)e[0], n = (size_t)e[1];
    const double *lo = e_lower(p, e), *hi = e_upper(p, e);
    for (size_t i = 0; i < n; ++i) {
      const double clipped = state[o + i] >= lo[i] ? state[o + i] : lo[i];
      state[o + i] = clipped <= hi[i] ? clipped : hi[i];
    }
  }
  return OB_OK;
}

/* ---- Dormand-Prince 5(4) (ob_c_ode_adapter, ob_c_ode45_lines) ---- */

static void e_ode_scatter(const e_program *p, double *state, const double *y) {
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    memcpy(state + e[0], y + offset, (size_t)e[1] * sizeof(double));
    offset += (size_t)e[1];
  }
}

static void e_ode_gather(const e_program *p, const double *state, double *y) {
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    memcpy(y + offset, state + e[0], (size_t)e[1] * sizeof(double));
    offset += (size_t)e[1];
  }
}

/* ob_ode_clamp: clamp_states on the packed vector. */
static void e_ode_clamp(const e_program *p, double *y) {
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    const size_t n = (size_t)e[1];
    if (e[4]) {
      const double *lo = e_lower(p, e), *hi = e_upper(p, e);
      for (size_t i = 0; i < n; ++i) {
        const double clipped = y[offset + i] >= lo[i] ? y[offset + i] : lo[i];
        y[offset + i] = clipped <= hi[i] ? clipped : hi[i];
      }
    }
    offset += n;
  }
}

/* adaptive_rhs: derivatives at (time, y), other states from base. */
static int e_ode_rhs(const e_program *p, double time, double end, const double *base, const double *y, double *dy) {
  double *state = p->ode_state, *v = p->rhs_v;
  memcpy(state, base, p->storage * sizeof(double));
  e_ode_scatter(p, state, y);
  const int left = time >= end;
  if (left) time = end;
  const int status = e_eval(p, time, state, v, left ? 1 : -1, NULL, NULL);
  if (status != OB_OK) return status;
  size_t offset = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    const size_t n = (size_t)e[1];
    if (!e[4]) {
      memcpy(dy + offset, v + e[2], n * sizeof(double));
    } else {
      /* A saturated output stops integrating outward; a nonzero level
         reset holds the state. */
      const double *lo = e_lower(p, e), *hi = e_upper(p, e);
      for (size_t i = 0; i < n; ++i) {
        const double rate = v[e[2] + i], output = v[e[3] + i];
        dy[offset + i] = (output >= hi[i] && rate > 0.0) || (output <= lo[i] && rate < 0.0) ? 0.0 : rate;
      }
      if (e[5]) {
        if (v[e_reset_signal(p, e)] != 0.0)
          for (size_t i = 0; i < n; ++i) dy[offset + i] = 0.0;
      }
    }
    offset += n;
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

/* ob_adaptive_step (flat, no delays, no event search: no accepted points). */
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
  if (p->limited) e_ode_clamp(p, x_old);
  e_ode_scatter(p, state, x_old);
  return OB_OK;
}

/* ---- schedule (ob_c_schedule_lines ob_process_hits; ob_codegen init and step) ---- */

/* ob_time_close: p->close is the emitted min (periods) / 16. */
static int e_time_close(const e_program *p, double a, double b, double origin) {
  return isfinite(a) && isfinite(b) && fabs(a-b) <= fmin(p->close,8.0*DBL_EPSILON*fmax(DBL_MIN,fmax(fabs(origin),fmax(fabs(a),fabs(b)))));
}

/* ob_tick_time of clock k. */
static double e_tick_time(const e_program *p, const e_model *m, size_t k) {
  return m->start_time + p->clock_times[2*k + 1] + m->tick[p->clocks[E_CLOCK_ROWS*k]]*p->clock_times[2*k];
}

/* Limited Integrator resets (ob_codegen reset_lines), before the committed
   evaluation: one probe evaluation supplies every reset signal. */
static int e_resets(const e_program *p, e_model *m, double time, const unsigned char *hit) {
  double *reset_probe = p->probe_v;
  const int reset_status = e_eval(p, time, m->state, reset_probe, 0, hit, p->probe_state);
  if (reset_status != OB_OK) return reset_status;
  for (size_t k = 0; k < p->nresets; ++k) {
    const int *e = p->resets + E_RESET_ROWS*k;
    const double signal = reset_probe[e[0]];
    int fire;
    const double memory = m->reset_memory[k];
    switch (e[1]) {
      case E_LEVEL:
        if (p->solver == 0) fire = signal != 0.0 || (m->reset_valid[k] && m->reset_memory[k] != 0.0);
        else fire = signal != 0.0;
        break;
      case E_LEVEL_HOLD: fire = signal != 0.0; break;
      case E_RISING:
        fire = m->reset_valid[k] && ((memory < 0.0 && signal >= 0.0) || (memory == 0.0 && signal > 0.0));
        break;
      case E_FALLING:
        fire = m->reset_valid[k] && ((memory > 0.0 && signal <= 0.0) || (memory == 0.0 && signal < 0.0));
        break;
      default:
        fire = m->reset_valid[k] && ((memory < 0.0 && signal >= 0.0) || (memory == 0.0 && signal > 0.0)
                                     || (memory > 0.0 && signal <= 0.0) || (memory == 0.0 && signal < 0.0));
        break;
    }
    if (fire)
      memcpy(m->state + e[2], p->pool + e[4], (size_t)e[3]*sizeof(double));
    m->reset_memory[k] = signal;
    m->reset_valid[k] = 1;
  }
  return OB_OK;
}

static int e_process_hits(const e_program *p, e_model *m, double time, int output, int commit_inherited) {
  unsigned char *hit = p->hit;
  memset(hit, 0, p->nblocks);
  for (size_t k = 0; k < p->ninherited; ++k) {
    const int *e = p->inherited + E_CLOCK_ROWS*k;
    if (commit_inherited && m->pending_valid[e[0]]) {
      memcpy(m->state + e[2], m->pending + e[2], (size_t)e[3]*sizeof(double));
      m->pending_valid[e[0]] = 0;
    }
  }
  for (size_t k = 0; k < p->nclocks; ++k) {
    const int *c = p->clocks + E_CLOCK_ROWS*k;
    if (!(time == m->start_time && p->clock_times[2*k + 1] > 0.0) && e_time_close(p, e_tick_time(p, m, k), time, m->start_time)) {
      hit[c[0]] = 1;
      if (c[1] != E_RATE_TRANSITION) {
        if (m->pending_valid[c[0]])
          memcpy(m->state + c[2], m->pending + c[2], (size_t)c[3]*sizeof(double));
      }
    }
  }
  for (size_t k = 0; k < p->nholds; ++k) {
    const int *h = p->holds + E_HOLD_ROWS*k;
    if (h[1]) hit[h[0]] = 1;
    else if (output) hit[h[0]] = 1;
  }
  if (p->nresets) {
    const int reset_status = e_resets(p, m, time, hit);
    if (reset_status != OB_OK) return reset_status;
  }
  int status = e_eval(p, time, m->state, m->value, 0, hit, m->state);
  if (status != OB_OK) return status;
  for (size_t k = 0; k < p->nclocks; ++k) {
    const int *c = p->clocks + E_CLOCK_ROWS*k;
    if (hit[c[0]]) {
      if (c[1] != E_RATE_TRANSITION) {
        const size_t so = (size_t)c[2], n = (size_t)c[3], source = (size_t)c[4];
        if (c[1] == E_UNIT_DELAY) {
          memcpy(m->pending + so, m->value + source, n*sizeof(double));
        } else {
          for (size_t i = 0; i < n; ++i)
            m->pending[so+i] = m->state[so+i] + p->clock_times[2*k]*m->value[source+i];
        }
        m->pending_valid[c[0]] = 1;
        for (size_t i = 0; i < n; ++i) if (!isfinite(m->pending[so+i])) return OB_NONFINITE;
      }
      const double previous = e_tick_time(p, m, k);
      if (m->tick[c[0]] >= 9007199254740991.0) return OB_BAD_ARGUMENT;
      m->tick[c[0]] += 1.0;
      const double next = e_tick_time(p, m, k);
      if (!isfinite(next) || next <= previous || next <= time) return OB_BAD_ARGUMENT;
    }
  }
  m->time = time;
  return OB_OK;
}

static int e_outputs(const e_program *p, e_model *m) {
  if (!m->initialized || !isfinite(m->time)) return OB_BAD_ARGUMENT;
  int status = e_eval(p, m->time, m->state, p->out_v, 0, NULL, NULL);
  if (status == OB_OK) memcpy(m->value, p->out_v, p->nvalues * sizeof(double));
  return status;
}

/* ob_model_init_inputs (no input provider), on the context in place. */
static int e_init(const e_program *p, e_model *m, double start_time) {
  if (!isfinite(start_time)) return OB_BAD_ARGUMENT;
  memset(m->state, 0, p->storage * sizeof(double));
  memset(m->pending, 0, p->storage * sizeof(double));
  memset(m->pending_valid, 0, p->nblocks);
  memset(m->tick, 0, p->nblocks * sizeof(double));
  memset(m->value, 0, p->nvalues * sizeof(double));
  if (p->nresets) {
    memset(m->reset_memory, 0, p->nresets * sizeof(double));
    memset(m->reset_valid, 0, p->nresets);
  }
  m->integration_steps = 0.0;
  m->time = start_time; m->start_time = start_time; m->initialized = 1;
  for (size_t k = 0; k < p->nclocks; ++k) {
    const double period = p->clock_times[2*k], offset = p->clock_times[2*k + 1];
    if (!isfinite(start_time + period) || start_time + period <= start_time) return OB_BAD_ARGUMENT;
    const double first = e_tick_time(p, m, k);
    if (!isfinite(first) || first < start_time || (offset > 0.0 && first <= start_time)) return OB_BAD_ARGUMENT;
  }
  for (size_t s = 0; s < p->ninit; ++s) {
    const int *e = p->init + E_INIT_ROWS*s;
    memcpy(m->state + e[0], p->pool + e[2], (size_t)e[1] * sizeof(double));
  }
  return e_process_hits(p, m, start_time, 1, 0);
}

/* ob_model_step (no delays), on the context in place. */
static int e_step(const e_program *p, e_model *m, double next_time) {
  if (!m->initialized || !isfinite(next_time) || next_time <= m->time)
    return OB_BAD_ARGUMENT;
  const double dt = next_time - m->time;
  if (!isfinite(dt)) return OB_BAD_ARGUMENT;
  int status = e_outputs(p, m);
  if (status != OB_OK) return status;
  for (size_t k = 0; k < p->ninherited; ++k) {
    const int *e = p->inherited + E_CLOCK_ROWS*k;
    const size_t so = (size_t)e[2], n = (size_t)e[3], source = (size_t)e[4];
    if (e[1] == E_UNIT_DELAY) {
      memcpy(m->pending + so, m->value + source, n*sizeof(double));
    } else {
      for (size_t i = 0; i < n; ++i)
        m->pending[so+i] = m->state[so+i] + dt*m->value[source+i];
    }
    m->pending_valid[e[0]] = 1;
    for (size_t i = 0; i < n; ++i) if (!isfinite(m->pending[so+i])) return OB_NONFINITE;
  }
  double start = m->time;
  double major_start = start;
  while (start < next_time) {
    double end = next_time;
    for (size_t k = 0; k < p->nclocks; ++k) {
      const double tick = e_tick_time(p, m, k);
      if (!isfinite(tick) || tick <= start) return OB_BAD_ARGUMENT;
      if (tick < end && !e_time_close(p, tick, next_time, m->start_time)) end = tick;
    }
    if (p->major) {
      /* ob_c_major_step: the bound counts from the last processed boundary. */
      const double major = major_start + p->maxstep;
      if (major < end && !e_time_close(p, major, end, m->start_time)) end = major;
      if (end <= start) return OB_BAD_ARGUMENT;
    }
    const double scheduled_end = end;
    if (p->ncont) {
      for (size_t s = 0; s < p->nsteps; ++s) {
        const double event = p->steps[s];
        if (event > start && event < end) end = event;
      }
      if (p->ninputs) {
        status = e_next_input_boundary(p, start, &end);
        if (status != OB_OK) return status;
      }
      if (p->solver == 1) {
        double accepted;
        status = e_adaptive_step(p, start, end, m->state, &accepted);
        if (status != OB_OK) return status;
        m->integration_steps += accepted;
      } else {
        if (p->limited) status = e_integrate_limited(p, start, end, m->state);
        else status = e_integrate(p, start, end, m->state);
        if (status != OB_OK) return status;
        m->integration_steps += 1.0;
      }
    }
    if (!isfinite(end) || end <= start) return OB_BAD_ARGUMENT;
    const int output = end == next_time;
    if (end == scheduled_end) {
      status = e_process_hits(p, m, end, output, output);
      if (status != OB_OK) return status;
      major_start = end;
    } else { m->time = end; }
    start = end;
  }
  return OB_OK;
}

/* ---- run on a worker thread (the gateway's ob_accel_run and launch) ---- */

typedef struct {
  const e_program *program;
  e_model *model;
  const double *times; size_t count;
  double *values; double *ticks;
  double steps; int status; size_t failed;
} ob_accel_job;

static void ob_accel_run(ob_accel_job *job) {
  const e_program *p = job->program;
  e_model *model = job->model;
  /* The gateway reports the committed context's step count, which a failed
     step leaves unchanged. */
  double committed = 0.0;
  job->failed = 0; job->steps = 0.0;
  job->status = e_init(p, model, job->times[0]);
  for (size_t s = 0; s < job->count; ++s) {
    if (s) {
      committed = model->integration_steps;
      job->status = e_step(p, model, job->times[s]);
    }
    if (job->status != OB_OK) { job->failed = s + 1; break; }
    committed = model->integration_steps;
    memcpy(job->values + s*p->nvalues, model->value, p->nvalues*sizeof(double));
    for (size_t k = 0; k < p->nclocks; ++k)
      job->ticks[k + s*p->nclocks] = model->tick[p->clocks[E_CLOCK_ROWS*k]];
  }
  job->steps = committed;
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
    case E_RATE:
      used = 6;
      if (r[3] < 0 || (long long)r[3] >= (long long)p->nblocks) e_fail_at("op", pc, "Rate Transition block outside the blocks");
      if (!e_range(r[4], n, (long long)p->nstates)) e_fail_at("op", pc, "held state outside the states");
      e_need_source(written, r[5], n, nv, pc);
      break;
    case E_LIMITED:
      used = 5;
      if (!e_range(r[3], n, (long long)p->nstates)) e_fail_at("op", pc, "limited state outside the states");
      if (!e_range(r[4], 2 * n, npool)) e_fail_at("op", pc, "bounds outside the pool");
      break;
    case E_INPUT:
      used = 4;
      if (!e_range(r[3], n, (long long)p->input_count)) e_fail_at("op", pc, "input outside the input values");
      break;
    default:
      e_fail_at("op", pc, "unknown opcode");
  }
  for (int k = used; k < E_FIELDS; ++k) if (r[k] != 0) e_fail_at("op", pc, "unused field is not 0");
  for (long long i = 0; i < n; ++i) if (written[dst + i]) e_fail_at("op", pc, "value written twice");
  memset(written + dst, 1, (size_t)n);
}

/* init: disjoint state ranges that cover [0, state_count) exactly. */
static void e_validate_init(const e_program *p) {
  unsigned char *covered = (unsigned char *)mxCalloc(p->storage, 1);
  long long total = 0;
  for (size_t c = 0; c < p->ninit; ++c) {
    const int *e = p->init + E_INIT_ROWS*c;
    if (e[1] < 1) e_fail_at("init", c, "count must be positive");
    if (!e_range(e[0], e[1], (long long)p->nstates)) e_fail_at("init", c, "state outside the states");
    for (long long i = 0; i < e[1]; ++i) if (covered[e[0] + i]) e_fail_at("init", c, "states overlap");
    memset(covered + e[0], 1, (size_t)e[1]);
    total += e[1];
    if (!e_range(e[2], e[1], (long long)p->npool)) e_fail_at("init", c, "initial value outside the pool");
  }
  if (total != (long long)p->nstates) e_fail("init does not cover every state");
  mxFree(covered);
}

/* cont: disjoint state ranges (discrete states are not continuous). */
static void e_validate_cont(e_program *p) {
  unsigned char *covered = (unsigned char *)mxCalloc(p->storage, 1);
  const long long nv = (long long)p->nvalues;
  long long total = 0;
  for (size_t c = 0; c < p->ncont; ++c) {
    const int *e = p->cont + E_CONT_ROWS*c;
    if (e[1] < 1) e_fail_at("cont", c, "count must be positive");
    if (!e_range(e[0], e[1], (long long)p->nstates)) e_fail_at("cont", c, "state outside the states");
    for (long long i = 0; i < e[1]; ++i) if (covered[e[0] + i]) e_fail_at("cont", c, "states overlap");
    memset(covered + e[0], 1, (size_t)e[1]);
    total += e[1];
    if (!e_range(e[2], e[1], nv)) e_fail_at("cont", c, "input outside the values");
    if (!e_range(e[3], e[1], nv)) e_fail_at("cont", c, "output outside the values");
    if (e[4] != 0 && e[4] != 1) e_fail_at("cont", c, "limited must be 0 or 1");
    if (e[5] != 0 && e[5] != 1) e_fail_at("cont", c, "level must be 0 or 1");
    if (e[6] < -1 || (long long)e[6] >= (long long)p->nresets) e_fail_at("cont", c, "reset index outside the resets");
    if (e[4]) {
      if (!e_range(e[7], 2 * (long long)e[1], (long long)p->npool)) e_fail_at("cont", c, "bounds outside the pool");
      if (e[5] && e[6] < 0) e_fail_at("cont", c, "a level reset needs a reset entry");
      p->limited = 1;
    } else if (e[5] || e[6] != -1 || e[7] != -1) {
      e_fail_at("cont", c, "an Integrator entry has no bounds or reset");
    }
  }
  p->ode_count = (size_t)total;
  mxFree(covered);
}

/* clocks and inherited: {block, kind, state, count, source}, blocks increasing. */
static void e_validate_clocks(const e_program *p, const int *table, size_t entries, const char *name, int kinds) {
  long long previous = -1;
  for (size_t k = 0; k < entries; ++k) {
    const int *e = table + E_CLOCK_ROWS*k;
    if (e[0] < 0 || (long long)e[0] >= (long long)p->nblocks) e_fail_at(name, k, "block outside the blocks");
    if (e[0] <= previous) e_fail_at(name, k, "blocks must increase");
    previous = e[0];
    if (e[1] < 0 || e[1] >= kinds) e_fail_at(name, k, "unknown kind");
    if (e[3] < 1) e_fail_at(name, k, "count must be positive");
    if (!e_range(e[2], e[3], (long long)p->nstates)) e_fail_at(name, k, "state outside the states");
    if (!e_range(e[4], e[3], (long long)p->nvalues)) e_fail_at(name, k, "source outside the values");
  }
}

/* inputs: tables inside the pool with finite nondecreasing knots and
   finite values (ob_input_signal's guarantees), flags 0 or 1, a repeating
   table zoh without zero_after with a finite positive step; sets
   input_count (the ports' components). */
static void e_validate_inputs(e_program *p) {
  const long long npool = (long long)p->npool;
  long long total = 0;
  for (size_t k = 0; k < p->ninputs; ++k) {
    const int *e = p->inputs + E_INPUT_ROWS*k;
    const long long rows = e[1], components = e[3];
    if (rows < 1) e_fail_at("inputs", k, "rows must be positive");
    if (components < 1) e_fail_at("inputs", k, "components must be positive");
    if (!e_range(e[0], rows, npool)) e_fail_at("inputs", k, "times outside the pool");
    if (!e_range(e[2], rows * components, npool)) e_fail_at("inputs", k, "values outside the pool");
    const double *times = p->pool + e[0], *values = p->pool + e[2];
    for (long long i = 0; i < rows; ++i) {
      if (!isfinite(times[i])) e_fail_at("inputs", k, "times must be finite");
      if (i > 0 && !(times[i] >= times[i-1])) e_fail_at("inputs", k, "times must be nondecreasing");
    }
    for (long long i = 0; i < rows * components; ++i)
      if (!isfinite(values[i])) e_fail_at("inputs", k, "values must be finite");
    for (int f = 4; f <= 6; ++f)
      if (e[f] != 0 && e[f] != 1) e_fail_at("inputs", k, "linear, zero_after and repeat must be 0 or 1");
    if (e[6]) {
      if (e[4] || e[5]) e_fail_at("inputs", k, "a repeating table must be zoh without zero_after");
      if (!e_range(e[7], 1, npool)) e_fail_at("inputs", k, "repeat step outside the pool");
      const double step = p->pool[e[7]];
      if (!isfinite(step) || !(step > 0.0)) e_fail_at("inputs", k, "repeat step must be finite and positive");
    } else if (e[7] != -1) {
      e_fail_at("inputs", k, "step pool offset must be -1 without repeat");
    }
    total += components;
    if (total > E_VALUE_LIMIT) e_fail_at("inputs", k, "input components outside 1..2^27");
  }
  p->input_count = (size_t)total;
}

static void e_load(e_program *p, const mxArray *s) {
  if (!mxIsStruct(s) || mxGetNumberOfElements(s) != 1) e_fail("expected a scalar struct");
  const mxArray *header = e_field(s, "header", mxINT32_CLASS, 0);
  const mxArray *ops = e_field(s, "ops", mxINT32_CLASS, E_FIELDS);
  const mxArray *pool = e_field(s, "pool", mxDOUBLE_CLASS, 0);
  const mxArray *init = e_field(s, "init", mxINT32_CLASS, E_INIT_ROWS);
  const mxArray *cont = e_field(s, "cont", mxINT32_CLASS, E_CONT_ROWS);
  const mxArray *steps = e_field(s, "steps", mxDOUBLE_CLASS, 0);
  const mxArray *ode = e_field(s, "ode", mxDOUBLE_CLASS, 0);
  const mxArray *clocks = e_field(s, "clocks", mxINT32_CLASS, E_CLOCK_ROWS);
  const mxArray *clock_times = e_field(s, "clock_times", mxDOUBLE_CLASS, 2);
  const mxArray *close = e_field(s, "close", mxDOUBLE_CLASS, 0);
  const mxArray *inherited = e_field(s, "inherited", mxINT32_CLASS, E_CLOCK_ROWS);
  const mxArray *holds = e_field(s, "holds", mxINT32_CLASS, E_HOLD_ROWS);
  const mxArray *resets = e_field(s, "resets", mxINT32_CLASS, E_RESET_ROWS);
  const mxArray *inputs = e_field(s, "inputs", mxINT32_CLASS, E_INPUT_ROWS);
  if (mxGetNumberOfElements(header) != 5) e_fail("header needs 5 elements");
  if (mxGetNumberOfElements(steps) && mxGetM(steps) != 1) e_fail("steps must be a row");
  if (mxGetNumberOfElements(ode) != 3) e_fail("ode needs 3 elements");
  const int *h = (const int *)mxGetData(header);
  if (h[0] != E_FORMAT) e_fail("unknown format");
  if (h[1] != 0 && h[1] != 1) e_fail("unknown solver");
  if (h[2] < 1 || h[2] > E_VALUE_LIMIT) e_fail("value count outside 1..2^27");
  if (h[3] < 0 || h[3] > h[2]) e_fail("state count outside 0..value count");
  if (h[4] < 1 || h[4] > E_VALUE_LIMIT) e_fail("block count outside 1..2^27");
  p->solver = h[1];
  p->nvalues = (size_t)h[2]; p->nstates = (size_t)h[3]; p->nblocks = (size_t)h[4];
  p->storage = p->nstates ? p->nstates : 1;
  p->ops = (const int *)mxGetData(ops); p->nops = mxGetNumberOfElements(ops) / E_FIELDS;
  p->pool = mxGetPr(pool); p->npool = mxGetNumberOfElements(pool);
  p->init = (const int *)mxGetData(init); p->ninit = mxGetNumberOfElements(init) / E_INIT_ROWS;
  p->cont = (const int *)mxGetData(cont); p->ncont = mxGetNumberOfElements(cont) / E_CONT_ROWS;
  p->steps = mxGetPr(steps); p->nsteps = mxGetNumberOfElements(steps);
  p->clocks = (const int *)mxGetData(clocks); p->nclocks = mxGetNumberOfElements(clocks) / E_CLOCK_ROWS;
  p->clock_times = mxGetPr(clock_times);
  p->inherited = (const int *)mxGetData(inherited);
  p->ninherited = mxGetNumberOfElements(inherited) / E_CLOCK_ROWS;
  p->holds = (const int *)mxGetData(holds); p->nholds = mxGetNumberOfElements(holds) / E_HOLD_ROWS;
  p->resets = (const int *)mxGetData(resets); p->nresets = mxGetNumberOfElements(resets) / E_RESET_ROWS;
  p->inputs = (const int *)mxGetData(inputs); p->ninputs = mxGetNumberOfElements(inputs) / E_INPUT_ROWS;
  const double *o = mxGetPr(ode);
  p->reltol = o[0]; p->abstol = o[1]; p->maxstep = o[2];
  if (!isfinite(p->reltol) || !(p->reltol > 0.0)) e_fail("reltol must be finite and positive");
  if (!isfinite(p->abstol) || !(p->abstol > 0.0)) e_fail("abstol must be finite and positive");
  if (!(p->maxstep > 0.0)) e_fail("maxstep must be positive");
  for (size_t k = 0; k < p->nsteps; ++k) if (!isfinite(p->steps[k])) e_fail_at("steps", k, "not finite");
  /* Input tables before the ops: E_INPUT records read the input buffer. */
  e_validate_inputs(p);
  /* Single assignment in execution order: every op writes values nobody
     wrote before and reads only values already computed. */
  unsigned char *written = (unsigned char *)mxCalloc(p->nvalues, 1);
  for (size_t pc = 0; pc < p->nops; ++pc) e_validate_op(p, p->ops + pc * E_FIELDS, pc, written);
  for (size_t i = 0; i < p->nvalues; ++i) if (!written[i]) e_fail("value never computed");
  mxFree(written);
  e_validate_init(p);
  /* Resets before cont: cont entries name reset rows. */
  for (size_t k = 0; k < p->nresets; ++k) {
    const int *e = p->resets + E_RESET_ROWS*k;
    if (!e_range(e[0], 1, (long long)p->nvalues)) e_fail_at("resets", k, "signal outside the values");
    if (e[1] < E_RISING || e[1] > E_LEVEL_HOLD) e_fail_at("resets", k, "unknown reset mode");
    if (e[3] < 1) e_fail_at("resets", k, "count must be positive");
    if (!e_range(e[2], e[3], (long long)p->nstates)) e_fail_at("resets", k, "state outside the states");
    if (!e_range(e[4], e[3], (long long)p->npool)) e_fail_at("resets", k, "initial value outside the pool");
  }
  e_validate_cont(p);
  /* Clocks: positive finite periods, offsets in [0, period), and the
     ob_time_close constant exactly when there is a clock. */
  e_validate_clocks(p, p->clocks, p->nclocks, "clocks", 3);
  e_validate_clocks(p, p->inherited, p->ninherited, "inherited", 2);
  if (mxGetNumberOfElements(clock_times) != 2 * p->nclocks) e_fail("clock_times needs one column per clock");
  for (size_t k = 0; k < p->nclocks; ++k) {
    const double period = p->clock_times[2*k], offset = p->clock_times[2*k + 1];
    if (!isfinite(period) || !(period > 0.0)) e_fail_at("clock_times", k, "period must be finite and positive");
    if (!isfinite(offset) || !(offset >= 0.0) || !(offset < period)) e_fail_at("clock_times", k, "offset outside [0, period)");
  }
  if (mxGetNumberOfElements(close) != (p->nclocks ? 1u : 0u)) e_fail("close must have one element exactly when there are clocks");
  if (p->nclocks) {
    p->close = mxGetPr(close)[0];
    if (!isfinite(p->close) || !(p->close > 0.0)) e_fail("close must be finite and positive");
  }
  int major = 0;
  for (size_t k = 0; k < p->nholds; ++k) {
    const int *e = p->holds + E_HOLD_ROWS*k;
    if (e[0] < 0 || (long long)e[0] >= (long long)p->nblocks) e_fail_at("holds", k, "block outside the blocks");
    if (e[1] != 0 && e[1] != 1) e_fail_at("holds", k, "major must be 0 or 1");
    major |= e[1];
  }
  /* ob_c_major_step: ode45 with a finite maxstep bounds the intervals. */
  p->major = major && p->solver == 1 && isfinite(p->maxstep);
  if (p->major && !p->nclocks) e_fail("a major-step hold needs a clock");
  /* Scratch arena: rhs_v out_v probe_v, probe_state k1 k2 k3 k4 stage
     ode_state, the ode45 buffers x_old x_new x_est stage k[7] fsal f0
     f1, and the input buffer; hit (per block) and saturated (per state). */
  const size_t nn = p->ode_count ? p->ode_count : 1;
  const size_t ni = p->input_count ? p->input_count : 1;
  double *arena = (double *)mxCalloc(3*p->nvalues + 7*p->storage + 14*nn + ni, sizeof(double));
  p->rhs_v = arena; p->out_v = p->rhs_v + p->nvalues; p->probe_v = p->out_v + p->nvalues;
  p->probe_state = p->probe_v + p->nvalues;
  p->k1 = p->probe_state + p->storage; p->k2 = p->k1 + p->storage; p->k3 = p->k2 + p->storage;
  p->k4 = p->k3 + p->storage; p->stage = p->k4 + p->storage; p->ode_state = p->stage + p->storage;
  p->ode = p->ode_state + p->storage;
  p->input = p->ode + 14*nn;
  p->hit = (unsigned char *)mxCalloc(p->nblocks + p->storage, 1);
  p->saturated = p->hit + p->nblocks;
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
  results[1] = mxCreateDoubleMatrix(p.nclocks, count, mxREAL);
  /* The context: state, pending, tick, value and reset memory; flags. */
  e_model model;
  memset(&model, 0, sizeof(model));
  const size_t resets = p.nresets ? p.nresets : 1;
  double *buffers = (double *)mxCalloc(2*p.storage + p.nblocks + p.nvalues + resets, sizeof(double));
  unsigned char *flags = (unsigned char *)mxCalloc(p.nblocks + resets, 1);
  model.state = buffers; model.pending = model.state + p.storage;
  model.tick = model.pending + p.storage; model.value = model.tick + p.nblocks;
  model.reset_memory = model.value + p.nvalues;
  model.pending_valid = flags; model.reset_valid = flags + p.nblocks;
  ob_accel_job job;
  job.program = &p; job.model = &model;
  job.times = mxGetPr(prhs[1]); job.count = count;
  job.values = mxGetPr(results[0]); job.ticks = mxGetPr(results[1]);
  job.status = OB_OK; job.failed = 0; job.steps = 0.0;
  if (!ob_accel_launch(&job)) { job.status = -1; job.failed = 1; }
  mxFree(buffers);
  mxFree(flags);
  mxFree(p.rhs_v);
  mxFree(p.hit);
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
