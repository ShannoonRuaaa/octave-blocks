% SPDX-License-Identifier: GPL-3.0-or-later
% Copyright (C) 2006-2026 The Octave Project Developers
% Copyright (C) 2026 Shannon Ruan
%
% Adapted for Octave Blocks from GNU Octave 11.3.0 solver implementation.
% This program is free software: you can redistribute it and/or modify
% it under the terms of the GNU General Public License as published by
% the Free Software Foundation, either version 3 of the License, or
% (at your option) any later version.
% This program is distributed in the hope that it will be useful,
% but WITHOUT ANY WARRANTY; without even the implied warranty of
% MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See COPYING.
% Sources and adaptation details: doc/LICENSING.md.

function text = ob_engine_source ()
  % C source of the precompiled engine behind accelerate = 'engine'.
  %
  %   text = ob_engine_source ()
  %
  % The C is kept verbatim in the block comment at the end of this file,
  % between the OB_ENGINE_SOURCE_BEGIN and OB_ENGINE_SOURCE_END marker
  % lines, and read back through mfilename: a comment needs no escaping.  CRLF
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
  % ob_c_schedule_lines, ob_c_ode45_lines, ob_c_ode_adapter and
  % ob_c_delay_lines emit for the flat path, so that a compiler given the same flags rounds every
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
  placeholder = ['/* OB_ENGINE_FIXED_' 'STEPS */'];
  if (numel (strfind (body, placeholder)) != 1)
    unavailable ('the fixed-step placeholder is missing or repeated');
  endif
  cases = {};
  for order = [1 2 3 5]
    cases = [cases {sprintf('case %d: {',10+order)} ...
             ob_c_fixed_step(sprintf('ode%d',order),'engine') {'  break; }'}];
  endfor
  body = strrep (body, placeholder, strjoin (cases, "\n"));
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
/* SPDX-License-Identifier: GPL-3.0-or-later
 * Copyright (C) 2006-2026 The Octave Project Developers
 * Copyright (C) 2026 Shannon Ruan
 * Adaptive solver adapted from GNU Octave 11.3.0. See doc/LICENSING.md.
 */
/* Octave Blocks precompiled engine (accelerate = 'engine'), program format 2.
 *
 *   [values, ticks, status, failed, steps, message, call, log] = ob_engine_<key> (program, t)
 *
 * program is the code struct that ob_engine_program builds (int32 tables
 * hold one record per column):
 *   header      int32 [format solver value_count state_count block_count]
 *               (solver 0 rk4, 1 ode45, 11/12/13/15 ode1/2/3/5)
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
 *   ode         double [reltol abstol maxstep] (fixed methods use maxstep)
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
 *   delays      int32 7 x d {width, input width, source value offset,
 *               capacity, initial pool offset, sample offset, value
 *               offset}: Transport Delays in id order (ob_codegen
 *               delay_info; the offsets locate each ring buffer in the
 *               context's history storage)
 *   delay_time  double [T per delay]
 *   delay_shortest double min (delay_time) (empty without delays)
 *   ext         int32 4 x x {block, arity, rows, cols}: user Functions (Function
 *               blocks without a C mapping) in host order, with their output
 *               shape
 *   ext_args    int32 3 x (sum of arities) {value offset, rows, cols}: their
 *               arguments (the blocks' sources), host order
 *   names       cell 1 x x of function names
 *   vm          int32 2 x L {op, arg}: postfix code of the translated
 *               Functions (E_TRANSLATED records name their range): 1 literal
 *               (pool offset), 2 input (argument index), 3 to 6 + - * /,
 *               7 negation, 8 C call (1..18: sin cos tan asin acos atan sinh
 *               cosh tanh exp log log10 sqrt fabs floor ceil round sign),
 *               9 ob_tr_pow, 10 ob_tr_min, 11 ob_tr_max, 12 ob_tr_hypot,
 *               13 atan2; arg 0 for ops 3..7 and 9..13
 *   folds       double 4 x F {function, a, b, value}: powers GCC may fold in
 *               the per-model C (function 1, ob_tr_pow); checked against
 *               this C library before the run
 * A program with user Functions takes a third argument, the private
 * helper ob_accelerate_call (a function handle):
 *
 *   [...] = ob_engine_<key> (program, t, helper)
 *
 * The outputs are those of the per-model accelerator gateway: values
 * (value_count x numel (t)), ticks (clock count x numel (t): the tick
 * counters of the clocks after each sample), status (0, 1, 2, 3, 5, 6, 7,
 * or 8, 9, 10 for a user Function that failed, returned another class or
 * shape, or a nonfinite value; 11 for a fold row this C library does not
 * match (nothing is run; call is the row, message its %.17g value); -1
 * without a worker thread), failed
 * (one-based sample of a failure, 0 on success), steps (integration
 * steps), message (the user Function failure's text, '' otherwise), call
 * (its one-based host index, 0 otherwise) and log (0 x 5).
 *
 *   s = ob_engine_<key> ('probe', x)
 *
 * is a diagnostic entry (see e_probe).
 *
 * Every routine below mirrors the C that ob_codegen, ob_c_input_lines,
 * ob_c_schedule_lines, ob_c_major_step, ob_c_delay_lines, ob_c_ode45_lines
 * and ob_c_ode_adapter emit for the flat path, operation by operation and in
 * the same order; the emitted compile-time sizes and constants are program
 * fields here.  Built with
 * ob_accelerate's flags (-O2 -ffp-contract=off), every floating-point
 * operation then rounds as in the per-model MEX file.  The gateway stops at
 * the first failed step, so the engine advances its one context in place
 * (the per-model C works on a copy, or in place with an undo record when it
 * has Transport Delays, and commits it only on success: the same values
 * whenever it succeeds).  Only the success path of the delay commit is
 * ported (ob_delay_finish clears the slots pruned by the step and moves
 * delay_base to the head; ob_delay_finish_init clears the unused slots and
 * the jump scratch): ob_delay_append's overflow test reads delay_base, so
 * it is part of the result.  A program without user Functions runs on a
 * new worker thread exactly like the gateway's (same floating-point
 * environment).  A program with user Functions runs on Octave's thread
 * under the trap flag, calling each Function via the helper (the gateway's
 * main-thread case; the gateway uses a worker only when its stack-held
 * context is large, and the engine keeps nothing model-sized on the
 * stack): every call is made on Octave's thread in both, in the same
 * order, and the MXCSR control bits and the C library results are the same
 * on both threads (the 'probe' entry checks it).  The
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
#include <fenv.h>
#if defined(__x86_64__) || defined(__i386__) || defined(_M_X64) || defined(_M_IX86)
#include <xmmintrin.h>
#define E_HAVE_MXCSR 1
#endif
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

enum { OB_OK = 0, OB_BAD_ARGUMENT = 1, OB_NONFINITE = 2, OB_INPUT_ERROR = 3, OB_DELAY_OVERFLOW = 5,
       OB_DELAY_SEGMENTS = 6, OB_STEP_FAILED = 7, OB_EXTERNAL_ERROR = 8, OB_EXTERNAL_SHAPE = 9,
       OB_EXTERNAL_NONFINITE = 10, OB_FOLD_MISMATCH = 11 };
enum { E_FORMAT = 2, E_FIELDS = 10, E_VALUE_LIMIT = 134217728 };
/* Transport Delay histories: at most 2^28 bytes (ob_codegen delay_info). */
#define E_HISTORY_LIMIT 268435456LL
enum { E_CONST = 1, E_TIME = 2, E_STEP = 3, E_STATE = 4, E_COPY = 5, E_MUL = 6, E_BINARY = 7,
       E_UNARY = 8, E_SAT = 9, E_DEADZONE = 10, E_SWITCH = 11, E_REDUCE = 12, E_RATE = 13,
       E_LIMITED = 14, E_INPUT = 15, E_DELAY = 16, E_EXTERNAL = 17, E_TRANSLATED = 18 };
/* Rows of the int32 tables. */
enum { E_INIT_ROWS = 3, E_CONT_ROWS = 8, E_CLOCK_ROWS = 5, E_HOLD_ROWS = 2, E_RESET_ROWS = 5,
       E_INPUT_ROWS = 8, E_DELAY_ROWS = 7, E_EXT_ROWS = 4, E_ARG_ROWS = 3, E_VM_ROWS = 2,
       E_FOLD_ROWS = 4 };
/* Translated expressions (E_TRANSLATED): VM ops and the stack capacity. */
enum { V_LIT = 1, V_IN = 2, V_ADD = 3, V_SUB = 4, V_MUL = 5, V_DIV = 6, V_NEG = 7, V_CALL1 = 8,
       V_POW = 9, V_MIN = 10, V_MAX = 11, V_HYPOT = 12, V_ATAN2 = 13, E_VM_STACK = 256 };
/* Clock and inherited kinds; reset modes. */
enum { E_UNIT_DELAY = 0, E_DISCRETE_INTEGRATOR = 1, E_RATE_TRANSITION = 2 };
enum { E_RISING = 1, E_FALLING = 2, E_EITHER = 3, E_LEVEL = 4, E_LEVEL_HOLD = 5 };

/* The per-model ode45 kernel's Butcher tables, spliced from ob_c_ode45_lines. */
/* OB_ENGINE_ODE45_TABLES */

typedef struct e_model e_model;
typedef struct ob_accel_host ob_accel_host;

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
  const int *delays; size_t ndelays;
  const double *delay_time; double delay_shortest;
  /* OB_DELAY_SAMPLE_STORAGE, OB_DELAY_VALUE_STORAGE, OB_DELAY_JUMP_STORAGE,
     OB_DELAY_ROW_STORAGE and OB_ODE_POINT_STORAGE (0 without accepted-point
     recording). */
  size_t delay_samples, delay_values, delay_jumps, delay_row, ode_points;
  double close;
  size_t nvalues, nstates, storage, nblocks, ode_count;
  int solver, limited, major;
  double reltol, abstol, maxstep;
  /* The context whose histories E_DELAY reads (the emitted ob_eval's model). */
  e_model *model;
  /* Scratch for the emitted code's stack arrays, one arena per call
     (input: ob_eval's input[OB_INPUT_STORAGE]; seg_initial, seg_final:
     ob_delay_segment's initial and final; point_*: the ode45 delay
     adapter's values, sample and y; row: ob_delay_record's row). */
  double *rhs_v, *out_v, *probe_v, *probe_state, *k1, *k2, *k3, *k4, *k5, *k6, *stage, *ode_state, *ode, *input;
  double *seg_initial, *seg_final, *point_values, *point_state, *point_y, *row;
  unsigned char *hit, *saturated;
  /* User Functions (the per-model ob_external_name, _arity, _rows and _cols
     tables): ext {block, arity, rows, cols} per host index, ext_args {value
     offset, rows, cols} per argument (arg_start: each host index's first
     column), names (C strings); arguments (an E_EXTERNAL record's input
     pointers, the emitted code's arguments[]) and slots (ob_accel_serve's
     in[]: the helper, the name and arity inputs) are scratch; host serves
     the calls (Octave's thread). */
  const int *ext; size_t next;
  const int *ext_args; size_t nargs;
  size_t *arg_start;
  char **names;
  const double **arguments;
  mxArray **slots;
  ob_accel_host *host;
  /* translate_functions: vm {op, arg} (the postfix code of every
     E_TRANSLATED record), folds {fn, a, b, expected} (constant powers the
     per-model C may fold, checked before the run) and the VM's stack
     (scratch). */
  const int *vm; size_t nvm;
  const double *folds; size_t nfolds;
  double *vm_stack;
} e_program;

/* ob_model: the context fields of the flat subset (heap arrays), the
   Transport Delay histories (ob_c_delay_lines 'fields') and the ode45
   accepted-point scratch (ode_t, ode_y). */
struct e_model {
  double *state, *pending, *tick, *value, *reset_memory;
  unsigned char *pending_valid, *reset_valid;
  double time, start_time, integration_steps;
  int initialized;
  size_t *delay_head, *delay_count, *delay_base;
  double *delay_start, *delay_t, *delay_u, *delay_jump, *ode_t, *ode_y;
  unsigned char *delay_left;
};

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
    case 9: for (size_t i = 0; i < n; ++i) out[i] = (E_B > E_A ? E_B : E_A); break;
    case 10:
      for (size_t i = 0; i < n; ++i)
        out[i] = (E_A == 0.0 && E_B == 0.0 ? 0.0 : atan2(E_A, E_B));
      break;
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
    case 19: for (size_t i = 0; i < n; ++i) out[i] = (-in[i]); break;
    case 20: for (size_t i = 0; i < n; ++i) out[i] = (in[i] == 0.0 ? 0.0 : sqrt(in[i])); break;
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
      const double tick = fmax((double)rows, floor((after-first)/step));
      double next = first + tick*step;
      if (next <= after) next = first + (tick+1.0)*step;
      if (!(next > after)) return OB_INPUT_ERROR;
      if (next < event) event = next;
    }
    {
      const size_t i = ob_input_upper_bound(times, rows, after);
      if (i < rows && times[i] < event) event = times[i];
    }
  }
  *before = event;
  return OB_OK;
}

/* ---- Transport Delay histories (ob_c_delay_lines 'support') ----
   The emitted tables become the delays record of d: ob_delay_width[d] is
   e[0], ob_delay_capacity[d] e[3], ob_delay_initial + ob_delay_initial_offset[d]
   the pool at e[4], ob_delay_sample_offset[d] e[5], ob_delay_value_offset[d]
   e[6]; ob_delay_time[d] is delay_time[d]. */

static const int *e_delay(const e_program *p, size_t d) { return p->delays + E_DELAY_ROWS*d; }

/* Octave evaluates scalar x^2 with pow(); a constant exponent would let
   the compiler substitute x*x, which can round differently. */
static volatile double ob_delay_two = 2.0;
/* same_instant(): the engine's time_equal with the delay as the spacing. */
static int ob_delay_same(double a, double b, double delay) {
  return fabs(a - b) <= fmin(delay/16.0, 8.0*DBL_EPSILON*fmax(fmax(fabs(a), fabs(b)), DBL_MIN));
}
static size_t ob_delay_slot(const e_program *p, const e_model *model, size_t d, size_t i) {
  const size_t capacity = (size_t)e_delay(p, d)[3];
  size_t slot = model->delay_head[d] + i;
  if (slot >= capacity) slot -= capacity;
  return slot;
}
static double ob_delay_t(const e_program *p, const e_model *model, size_t d, size_t i) {
  return model->delay_t[(size_t)e_delay(p, d)[5] + ob_delay_slot(p, model, d, i)];
}
static const double *ob_delay_u(const e_program *p, const e_model *model, size_t d, size_t i) {
  const int *r = e_delay(p, d);
  return model->delay_u + (size_t)r[6] + ob_delay_slot(p, model, d, i)*(size_t)r[0];
}
/* Number of samples at or before time: Octave lookup(t, time). */
static size_t ob_delay_count_le(const e_program *p, const e_model *model, size_t d, double time) {
  size_t low = 0, high = model->delay_count[d];
  while (low < high) {
    const size_t middle = low + (high - low)/2;
    if (ob_delay_t(p, model, d, middle) <= time) low = middle + 1; else high = middle;
  }
  return low;
}
/* Slope at zero-based sample i, element e: the derivative of the quadratic
   through i and its neighbours, never across a stored jump. */
static double ob_delay_slope(const e_program *p, const e_model *model, size_t d, size_t i, size_t e) {
  const size_t n = model->delay_count[d];
  const double ti = ob_delay_t(p, model, d, i), ui = ob_delay_u(p, model, d, i)[e];
  const int left = i > 0 && ob_delay_t(p, model, d, i-1) < ti;
  const int right = i + 1 < n && ob_delay_t(p, model, d, i+1) > ti;
  if (left && right) {
    const double h0 = ti - ob_delay_t(p, model, d, i-1), h1 = ob_delay_t(p, model, d, i+1) - ti;
    const double s0 = (ui - ob_delay_u(p, model, d, i-1)[e])/h0;
    const double s1 = (ob_delay_u(p, model, d, i+1)[e] - ui)/h1;
    return (h1*s0 + h0*s1)/(h0 + h1);
  } else if (right) {
    const double t1 = ob_delay_t(p, model, d, i+1), u1 = ob_delay_u(p, model, d, i+1)[e];
    const double h0 = t1 - ti, s0 = (u1 - ui)/h0;
    if (i + 2 < n && ob_delay_t(p, model, d, i+2) > t1) {
      const double h1 = ob_delay_t(p, model, d, i+2) - t1, s1 = (ob_delay_u(p, model, d, i+2)[e] - u1)/h1;
      return s0*(2.0*h0 + h1)/(h0 + h1) - s1*h0/(h0 + h1);
    }
    return s0;
  } else if (left) {
    const double t0 = ob_delay_t(p, model, d, i-1), u0 = ob_delay_u(p, model, d, i-1)[e];
    const double h1 = ti - t0, s1 = (ui - u0)/h1;
    if (i >= 2 && ob_delay_t(p, model, d, i-2) < t0) {
      const double h0 = t0 - ob_delay_t(p, model, d, i-2), s0 = (u0 - ob_delay_u(p, model, d, i-2)[e])/h0;
      return s1*(2.0*h1 + h0)/(h0 + h1) - s0*h1/(h0 + h1);
    }
    return s1;
  }
  return 0.0;
}
static void ob_delay_copy(const e_program *p, const e_model *model, size_t d, size_t i, double *y) {
  memcpy(y, ob_delay_u(p, model, d, i), (size_t)e_delay(p, d)[0]*sizeof(double));
}
/* Delayed output; left selects the left limit at a jump or at start + T. */
static void ob_delay_output(const e_program *p, const e_model *model, size_t d, double time, int left, double *y) {
  const int *r = e_delay(p, d);
  const double *initial = p->pool + r[4];
  const size_t n = model->delay_count[d], w = (size_t)r[0];
  const double delay = p->delay_time[d];
  if (n == 0) { memcpy(y, initial, w*sizeof(double)); return; }
  const double start = model->delay_start[d], boundary = start + delay;
  const int at_start = ob_delay_same(time, boundary, delay);
  if ((time < boundary && !at_start) || (left && at_start)) {
    memcpy(y, initial, w*sizeof(double));
    return;
  }
  double tau = time - delay;
  if (!(tau >= start)) tau = start;
  if (at_start) tau = start;
  size_t k = ob_delay_count_le(p, model, d, tau);
  /* A query at a sample's shifted time reads that sample exactly. */
  if (k < n && ob_delay_same(ob_delay_t(p, model, d, k) + delay, time, delay)) {
    tau = ob_delay_t(p, model, d, k); k += 1;
    while (k < n && ob_delay_t(p, model, d, k) == tau) k += 1;
  } else if (k > 0 && ob_delay_t(p, model, d, k-1) != tau
             && ob_delay_same(ob_delay_t(p, model, d, k-1) + delay, time, delay)) {
    tau = ob_delay_t(p, model, d, k-1);
  }
  const double last = ob_delay_t(p, model, d, n-1);
  if (tau >= last) {
    k = n;
    if (left && tau == last && k > 1 && ob_delay_t(p, model, d, k-2) == last) k -= 1;
    ob_delay_copy(p, model, d, k-1, y);
    return;
  }
  if (k < 1) k = 1;
  if (left && ob_delay_t(p, model, d, k-1) == tau) {
    while (k > 1 && ob_delay_t(p, model, d, k-2) == tau) k -= 1;
    ob_delay_copy(p, model, d, k-1, y);
    return;
  }
  const double a = ob_delay_t(p, model, d, k-1), b = ob_delay_t(p, model, d, k);
  if (b == a) { ob_delay_copy(p, model, d, k, y); return; }
  const double h = b - a, weight = (tau - a)/h;
  const double h00 = (1.0 + 2.0*weight)*pow(1.0 - weight, ob_delay_two);
  const double h10 = weight*pow(1.0 - weight, ob_delay_two);
  const double h01 = pow(weight, ob_delay_two)*(3.0 - 2.0*weight);
  const double h11 = pow(weight, ob_delay_two)*(weight - 1.0);
  const double *ua = ob_delay_u(p, model, d, k-1), *ub = ob_delay_u(p, model, d, k);
  for (size_t e = 0; e < w; ++e) {
    const double da = ob_delay_slope(p, model, d, k-1, e), db = ob_delay_slope(p, model, d, k, e);
    y[e] = h00*ua[e] + h10*h*da + h01*ub[e] + h11*h*db;
  }
}
/* Zero one physical slot: unused slots are kept zero (see ob_delay_finish). */
static void ob_delay_clear(const e_program *p, e_model *model, size_t d, size_t slot) {
  const int *r = e_delay(p, d);
  model->delay_t[(size_t)r[5] + slot] = 0.0;
  memset(model->delay_u + (size_t)r[6] + slot*(size_t)r[0], 0, (size_t)r[0]*sizeof(double));
  model->delay_left[(size_t)r[5] + slot] = 0;
}
static int ob_delay_append(const e_program *p, e_model *model, size_t d, double time, const double *row, int left) {
  const int *r = e_delay(p, d);
  const size_t n = model->delay_count[d], capacity = (size_t)r[3];
  /* Slots live when the step began are not reused before it commits, so
     a failed step is undone without copying the history. */
  const size_t pruned = (model->delay_head[d] + capacity - model->delay_base[d]) % capacity;
  if (pruned + n >= capacity) return OB_DELAY_OVERFLOW;
  const size_t slot = ob_delay_slot(p, model, d, n);
  model->delay_t[(size_t)r[5] + slot] = time;
  memcpy(model->delay_u + (size_t)r[6] + slot*(size_t)r[0], row, (size_t)r[0]*sizeof(double));
  model->delay_left[(size_t)r[5] + slot] = (unsigned char)(left != 0);
  model->delay_count[d] = n + 1;
  return OB_OK;
}
/* Record an accepted input sample; left marks a left limit. */
static int ob_delay_record(const e_program *p, e_model *model, size_t d, double time, const double *input, size_t input_width, int left) {
  const int *r = e_delay(p, d);
  const size_t w = (size_t)r[0];
  const double delay = p->delay_time[d];
  double *row = p->row;
  /* A scalar input expands to a matrix initial output's shape. */
  for (size_t e = 0; e < w; ++e) row[e] = input[input_width == 1 ? 0 : e];
  size_t n = model->delay_count[d];
  if (n > 0 && time < ob_delay_t(p, model, d, n-1)) return OB_BAD_ARGUMENT;
  if (n == 0) model->delay_start[d] = time;
  /* Prune before changing the tail.  ob_transport_delay prunes afterwards;
     the result is the same because the last two samples always survive
     and the new sample lies after time - delay, but appending to a
     pruned buffer needs one slot less. */
  size_t keep = ob_delay_count_le(p, model, d, time - delay);
  if (keep > 0) {
    while (keep > 1 && ob_delay_t(p, model, d, keep-2) == ob_delay_t(p, model, d, keep-1)) keep -= 1;
    keep = keep > 1 ? keep - 1 : 1;
    if (keep > 1) {
      model->delay_head[d] = ob_delay_slot(p, model, d, keep-1);
      model->delay_count[d] -= keep - 1;
    }
  }
  n = model->delay_count[d];
  if (n == 0) return ob_delay_append(p, model, d, time, row, left);
  const double last = ob_delay_t(p, model, d, n-1);
  const size_t slot = ob_delay_slot(p, model, d, n-1);
  double *last_u = model->delay_u + (size_t)r[6] + slot*w;
  unsigned char *last_left = model->delay_left + (size_t)r[5] + slot;
  int same_row = 1;
  for (size_t e = 0; e < w; ++e) if (last_u[e] != row[e]) same_row = 0;
  if (time > last && ob_delay_same(time, last, delay)) {
    /* One instant a few ulps apart: the later sample is the right limit. */
    if (!same_row) {
      if (n > 1 && ob_delay_t(p, model, d, n-2) == last) memcpy(last_u, row, w*sizeof(double));
      else { *last_left = 1; return ob_delay_append(p, model, d, last, row, 0); }
    }
  } else if (time == last) {
    if (!left && *last_left && !same_row) return ob_delay_append(p, model, d, time, row, 0);
    if (n > 1 && ob_delay_t(p, model, d, n-2) == time && left) {
      /* A repeated left sample replaces the stored jump. */
      ob_delay_clear(p, model, d, slot);
      model->delay_count[d] = n - 1;
      const size_t previous = ob_delay_slot(p, model, d, n-2);
      last_u = model->delay_u + (size_t)r[6] + previous*w;
      last_left = model->delay_left + (size_t)r[5] + previous;
    }
    memcpy(last_u, row, w*sizeof(double));
    *last_left = (unsigned char)(left != 0);
  } else {
    return ob_delay_append(p, model, d, time, row, left);
  }
  return OB_OK;
}
static int ob_delay_record_all(const e_program *p, e_model *model, double time, const double *v, int left) {
  int status;
  for (size_t d = 0; d < p->ndelays; ++d) {
    const int *r = e_delay(p, d);
    status = ob_delay_record(p, model, d, time, v + r[2], (size_t)r[1], left);
    if (status != OB_OK) return status;
  }
  return OB_OK;
}
/* ob_delay_finish after a successful step: clear the slots pruned by the
   step (unused slots are kept zero) and start the next step at the head. */
static void e_delay_commit(const e_program *p, e_model *model) {
  for (size_t d = 0; d < p->ndelays; ++d) {
    const size_t capacity = (size_t)e_delay(p, d)[3];
    const size_t pruned = (model->delay_head[d] + capacity - model->delay_base[d]) % capacity;
    for (size_t i = 0; i < pruned; ++i) ob_delay_clear(p, model, d, (model->delay_base[d] + i) % capacity);
    model->delay_base[d] = model->delay_head[d];
  }
}
/* ob_delay_finish_init after a successful initialization. */
static void e_delay_commit_init(const e_program *p, e_model *model) {
  for (size_t d = 0; d < p->ndelays; ++d) {
    /* A context may hold anything before its first initialization. */
    for (size_t i = model->delay_count[d]; i < (size_t)e_delay(p, d)[3]; ++i) ob_delay_clear(p, model, d, ob_delay_slot(p, model, d, i));
  }
  memset(model->delay_jump, 0, p->delay_jumps*sizeof(double));
}

/* ---- user Functions (the gateway's external_lines, ob_accelerate_gateway) ----
   The host side of ob_external_call, ported with only these substitutions:
   the program's ext, ext_args and names tables for ob_external_arity,
   ob_external_rows, ob_external_cols and ob_external_name, and the
   program's slots (arity + 2 pointers) for in[OB_EXTERNAL_WIDTH + 1].  A
   program with user Functions always runs on Octave's thread (the
   gateway's main-thread case: no worker, no handshake), so ob_external_call
   serves each call directly.  The host lives in the program, not in a
   static, so a Function that runs another engine program does not
   disturb this one. */
struct ob_accel_host {
  const mxArray *helper;
  size_t index; const double *const *inputs; double *output; int status;
  size_t failed; char message[1024];
  const e_program *program;
};
/* Main thread: evaluate one Function block. */
static void ob_accel_serve(ob_accel_host *host) {
  const e_program *p = host->program;
  const int *x = p->ext + E_EXT_ROWS*host->index;
  const int *args = p->ext_args + E_ARG_ROWS*p->arg_start[host->index];
  const size_t index = host->index, arity = (size_t)x[1];
  const size_t rows = (size_t)x[2], cols = (size_t)x[3];
  mxArray **in = p->slots, *out[2] = {NULL, NULL};
  in[0] = (mxArray *)host->helper;
  in[1] = NULL;
  for (size_t k = 0; k < arity; ++k) {
    const size_t r = (size_t)args[E_ARG_ROWS*k + 1], c = (size_t)args[E_ARG_ROWS*k + 2];
    in[2+k] = mxCreateDoubleMatrix(r, c, mxREAL);
    memcpy(mxGetPr(in[2+k]), host->inputs[k], r*c*sizeof(double));
    if (r*c > 1) {
      /* mexCallMATLAB lends a non-scalar input's buffer to the function
         instead of copying it: a function that kept the input (in a
         persistent, a global or a handle) would read freed memory once
         the array is destroyed below.  The helper returns a copy that
         Octave owns; if that fails the array is passed as before. */
      mxArray *own_in[3], *own[1] = {NULL};
      own_in[0] = (mxArray *)host->helper; own_in[1] = mxCreateLogicalScalar(1); own_in[2] = in[2+k];
      if (mexCallMATLAB(1, own, 3, own_in, "feval") != 0 && own[0]) { mxDestroyArray(own[0]); own[0] = NULL; }
      if (own[0]) { mxDestroyArray(in[2+k]); in[2+k] = own[0]; }
      mxDestroyArray(own_in[1]);
    }
  }
  host->status = OB_OK;
  /* The helper captures an error without re-executing the Function. */
  {
    in[1] = mxCreateString(p->names[index]);
    if (mexCallMATLAB(2, out, (int)(2 + arity), in, "feval") != 0) out[0] = out[1] = NULL;
    if (!out[1]) {
      host->status = OB_EXTERNAL_ERROR;
      snprintf(host->message, sizeof(host->message), "the call failed");
    } else if (mxGetNumberOfElements(out[1]) > 0) {
      host->status = OB_EXTERNAL_ERROR;
      if (mxGetString(out[1], host->message, sizeof(host->message)) != 0)
        host->message[sizeof(host->message) - 1] = 0;
    }
  }
  if (host->status == OB_OK) {
    if (!out[0] || !mxIsDouble(out[0]) || mxIsComplex(out[0]) || mxIsSparse(out[0])
        || mxGetNumberOfDimensions(out[0]) != 2 || mxGetM(out[0]) != rows || mxGetN(out[0]) != cols) {
      host->status = OB_EXTERNAL_SHAPE;
      char size[96] = "", part[32];
      if (out[0]) {
        const mwSize *dims = mxGetDimensions(out[0]);
        for (mwSize d = 0; d < mxGetNumberOfDimensions(out[0]) && strlen(size) + 24 < sizeof(size); ++d) {
          snprintf(part, sizeof(part), d ? "x%lu" : "%lu", (unsigned long)dims[d]);
          strcat(size, part);
        }
      }
      snprintf(host->message, sizeof(host->message), "returned %s%s %s value; the compiled model needs a real double %lux%lu matrix",
               out[0] && mxIsComplex(out[0]) ? "a complex " : "a ", out[0] ? mxGetClassName(out[0]) : "no", size,
               (unsigned long)rows, (unsigned long)cols);
    } else {
      /* ob_run keeps NaN/Inf results (a Scope accepts them), but the compiled
         model stops on any nonfinite signal: unsupported, so that
         accelerate='auto' falls back to the interpreter. */
      const double *result = mxGetPr(out[0]);
      for (size_t i = 0; i < rows*cols; ++i) if (!isfinite(result[i])) { host->status = OB_EXTERNAL_NONFINITE; break; }
      if (host->status == OB_OK) memcpy(host->output, result, rows*cols*sizeof(double));
      else snprintf(host->message, sizeof(host->message), "returned a nonfinite value; the compiled model needs finite signals");
    }
  }
  if (host->status != OB_OK && !host->failed) host->failed = index + 1;
  if (in[1]) mxDestroyArray(in[1]);
  for (size_t k = 2; k < 2 + arity; ++k) mxDestroyArray(in[k]);
  for (size_t k = 0; k < 2; ++k) if (out[k]) mxDestroyArray(out[k]);
}
/* Simulation side: always on Octave's thread here. */
static int ob_external_call(const e_program *p, size_t index, const double *const *inputs, double *output) {
  ob_accel_host *host = p->host;
  host->index = index; host->inputs = inputs; host->output = output;
  ob_accel_serve(host);
  return host->status;
}

/* ---- translated expressions (translate_functions) ---- */

/* ob_codegen translation_helpers, verbatim: NaN for a NaN operand (and
   ob_tr_pow for a negative base with an exponent that is not an int), so
   that the Octave function decides such an evaluation. */
static double ob_tr_pow(double a, double b) {
  if (isnan(a) || isnan(b)) return NAN;
  if (a < 0.0 && !(b > -2147483648.0 && b < 2147483647.0 && b == floor(b))) return NAN;
  return pow(a, b);
}
static double ob_tr_min(double a, double b) { return (isnan(a) || isnan(b)) ? NAN : (b < a ? b : a); }
static double ob_tr_max(double a, double b) { return (isnan(a) || isnan(b)) ? NAN : (b > a ? b : a); }
static double ob_tr_hypot(double a, double b) { return (isnan(a) || isnan(b)) ? NAN : hypot(a, b); }

/* CALL1: the C calls of ob_c_function's templates (1..17) and its sign
   template (18). */
static double e_call1(int fn, double x) {
  switch (fn) {
    case 1: return sin(x);
    case 2: return cos(x);
    case 3: return tan(x);
    case 4: return asin(x);
    case 5: return acos(x);
    case 6: return atan(x);
    case 7: return sinh(x);
    case 8: return cosh(x);
    case 9: return tanh(x);
    case 10: return exp(x);
    case 11: return log(x);
    case 12: return log10(x);
    case 13: return sqrt(x);
    case 14: return fabs(x);
    case 15: return floor(x);
    case 16: return ceil(x);
    case 17: return round(x);
    default: return (isnan(x) ? NAN : (double)((x > 0.0) - (x < 0.0)));
  }
}

/* A translated expression in postfix order (ob_engine_program vm_parse):
   each C operation once, on the same operands, so every value rounds as
   in the expression the per-model C computes (the sign template's three
   identical operands are one value).  in: the block's sources (ob_in). */
static double e_vm(const e_program *p, const int *code, size_t length, const double *const *in) {
  double *s = p->vm_stack;
  size_t top = 0;
  for (size_t i = 0; i < length; ++i) {
    const int op = code[E_VM_ROWS*i], arg = code[E_VM_ROWS*i + 1];
    switch (op) {
      case V_LIT: s[top++] = p->pool[arg]; break;
      case V_IN: s[top++] = in[arg][0]; break;
      case V_NEG: s[top-1] = (-s[top-1]); break;
      case V_CALL1: s[top-1] = e_call1(arg, s[top-1]); break;
      default: {
        const double a = s[top-2], b = s[top-1];
        double r;
        switch (op) {
          case V_ADD: r = (a + b); break;
          case V_SUB: r = (a - b); break;
          case V_MUL: r = (a * b); break;
          case V_DIV: r = (a / b); break;
          case V_POW: r = ob_tr_pow(a, b); break;
          case V_MIN: r = ob_tr_min(a, b); break;
          case V_MAX: r = ob_tr_max(a, b); break;
          case V_HYPOT: r = ob_tr_hypot(a, b); break;
          default: r = atan2(a, b); break;
        }
        s[top-2] = r;
        --top;
        break;
      }
    }
  }
  return s[0];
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
        /* Simulink ode4 samples the new value even at the last stage. */
        out[0] = (time < q[0] || (!r[4] && left && time == q[0])) ? q[1] : q[2];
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
      case E_DELAY: ob_delay_output(p, p->model, (size_t)r[3], time, left, out); break;
      case E_EXTERNAL: {
        /* A user Function: arguments are the block's sources in this
           evaluation's values, as the emitted arguments[]. */
        const size_t host = (size_t)r[3], arity = (size_t)p->ext[E_EXT_ROWS*host + 1];
        const int *args = p->ext_args + E_ARG_ROWS*p->arg_start[host];
        const double **arguments = p->arguments;
        for (size_t k = 0; k < arity; ++k) arguments[k] = v + args[E_ARG_ROWS*k];
        const int external_status = ob_external_call(p, host, arguments, out);
        if (external_status != OB_OK) return external_status;
        break;
      }
      case E_TRANSLATED: {
        /* A user Function translated to C (scalar inputs and output): its
           expression, else (NaN or Inf) the host call, as emitted. */
        const size_t host = (size_t)r[3], arity = (size_t)p->ext[E_EXT_ROWS*host + 1];
        const int *args = p->ext_args + E_ARG_ROWS*p->arg_start[host];
        const double **arguments = p->arguments;
        for (size_t k = 0; k < arity; ++k) arguments[k] = v + args[E_ARG_ROWS*k];
        const double ob_r = e_vm(p, p->vm + E_VM_ROWS*(size_t)r[4], (size_t)r[5], arguments);
        if (isfinite(ob_r)) {
          out[0] = ob_r;
        } else {
          const int external_status = ob_external_call(p, host, arguments, out);
          if (external_status != OB_OK) return external_status;
        }
        break;
      }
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

/* ---- Fixed steps with optional Limited Integrators ---- */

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

/* initial: the values already evaluated at start (the Transport Delay
   segment loop), or NULL. */
static int e_integrate_limited(const e_program *p, double start, double end, double *state, const double *initial) {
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
  double *k5 = p->k5, *k6 = p->k6;
  switch (p->solver) {
  case 0:
  if (initial) e_derivatives(p, initial, saturated, k1);
  else { status = e_rhs_limited(p, start, state, k1, 0, saturated); if (status != OB_OK) return status; }
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h/2.0*k1[i];
  status = e_rhs_limited(p, start + h/2.0, stage, k2, 0, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h/2.0*k2[i];
  status = e_rhs_limited(p, start + h/2.0, stage, k3, 0, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) stage[i] = state[i] + h*k3[i];
  status = e_rhs_limited(p, end, stage, k4, 1, saturated); if (status != OB_OK) return status;
  for (size_t i = 0; i < count; ++i) state[i] += h/6.0*(k1[i] + 2.0*k2[i] + 2.0*k3[i] + k4[i]);
  break;
  /* OB_ENGINE_FIXED_STEPS */
  default: return OB_BAD_ARGUMENT;
  }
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

/* ob_adaptive_step (flat, no event search).  Accepted points (time, y)
   are stored when ode_t is not NULL (the Transport Delay adapter); *points
   counts them and more than storage of them is OB_DELAY_OVERFLOW. */
static int e_adaptive_step(const e_program *p, double start, double end, double *state,
                           double *ode_t, double *ode_y, size_t storage, size_t *points, double *steps) {
  const size_t n = p->ode_count;
  double *x_old = p->ode, *x_new = x_old + n, *x_est = x_new + n, *stage = x_est + n;
  double *k = stage + n, *fsal = k + 7*n, *f0 = fsal + n, *f1 = f0 + n;
  double aa[5], cc[6], ee[7];
  const double *base = state;
  int status;
  const size_t active = n;
  *points = 0; *steps = 0.0;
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
      if (ode_t) {
        if (*points >= storage) return OB_DELAY_OVERFLOW;
        ode_t[*points] = t_new;
        memcpy(ode_y + *points * n, x_new, n * sizeof(double));
      }
      *points += 1;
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

/* ob_c_ode_adapter's ob_integrate with Transport Delays: one delay
   segment, then every accepted interior point (right limits, in order)
   recorded after the whole segment, as ob_run does. */
static int e_delay_adaptive(const e_program *p, e_model *model, double start, double end, double *state) {
  size_t points = 0;
  double steps = 0.0;
  int status = e_adaptive_step(p, start, end, state, model->ode_t, model->ode_y, p->ode_points, &points, &steps);
  if (status == OB_OK) model->integration_steps += steps;
  for (size_t q = 0; status == OB_OK && q + 1 < points; ++q) {
    /* Record only distinct interior samples, as in ob_c_ode_adapter. */
    if (model->ode_t[q] <= start || model->ode_t[q] >= end || model->ode_t[q] == model->ode_t[q+1]) continue;
    double *sample = p->point_state, *values = p->point_values, *y = p->point_y;
    memcpy(sample, model->state, p->storage * sizeof(double));
    memcpy(y, model->ode_y + q * p->ode_count, p->ode_count * sizeof(double));
    if (p->limited) e_ode_clamp(p, y);
    e_ode_scatter(p, sample, y);
    status = e_eval(p, model->ode_t[q], sample, values, 0, NULL, NULL);
    if (status == OB_OK) status = ob_delay_record_all(p, model, model->ode_t[q], values, 0);
  }
  /* Scratch is not context state: keep it zero between calls. */
  if (points > p->ode_points) points = p->ode_points;
  memset(model->ode_t, 0, points * sizeof(double));
  memset(model->ode_y, 0, points * p->ode_count * sizeof(double));
  return status;
}

/* ---- Transport Delay intervals (ob_c_delay_lines 'interval') ---- */

/* Is time the same instant as an existing boundary of [start, finish]:
   an endpoint, a Step time, an input knot inside, or a kept jump?  The
   Step times and the input tables (static branch) come from the program. */
static int ob_delay_near(const e_program *p, double start, double finish, double time,
                         double delay, const double *jumps, size_t jump_count, int *near_boundary) {
  *near_boundary = 1;
  if (ob_delay_same(start, time, delay) || ob_delay_same(finish, time, delay)) return OB_OK;
  for (size_t s = 0; s < p->nsteps; ++s) {
    const double step = p->steps[s];
    if (step > start && step < finish && ob_delay_same(step, time, delay)) return OB_OK;
  }
  for (size_t port = 0; port < p->ninputs; ++port) {
    const int *e = p->inputs + E_INPUT_ROWS*port;
    const double *knots = p->pool + e[0];
    const size_t rows = (size_t)e[1];
    if (e[6]) {
      const double step = p->pool[e[7]];
      const double tick = fmax((double)rows, round((time-knots[0])/step));
      const double knot = knots[0] + tick*step;
      if (knot > start && knot < finish && ob_delay_same(knot,time,delay)) return OB_OK;
    }
    for (size_t i = ob_input_upper_bound(knots, rows, time - delay/8.0);
         i < rows && knots[i] <= time + delay/8.0; ++i)
      if (knots[i] > start && knots[i] < finish && ob_delay_same(knots[i], time, delay)) return OB_OK;
  }
  for (size_t j = 0; j < jump_count; ++j) if (ob_delay_same(jumps[j], time, delay)) return OB_OK;
  *near_boundary = 0;
  return OB_OK;
}
/* One segment: right limits at an interior boundary, fixed step (or the ode45
   adapter), left limits at its end. */
static int ob_delay_segment(const e_program *p, e_model *work, double begin, double end, int first) {
  double *initial = p->seg_initial, *final = p->seg_final;
  int status;
  if (!first) {
    status = e_eval(p, begin, work->state, initial, -1, NULL, NULL);
    if (status != OB_OK) return status;
    status = ob_delay_record_all(p, work, begin, initial, 0);
    if (status != OB_OK) return status;
  }
  if (p->ncont) {
    if (p->solver == 1) {
      status = e_delay_adaptive(p, work, begin, end, work->state);
      if (status != OB_OK) return status;
    } else {
      status = e_integrate_limited(p, begin, end, work->state, first ? NULL : initial);
      if (status != OB_OK) return status;
      work->integration_steps += 1.0;
    }
  }
  status = e_eval(p, end, work->state, final, 1, NULL, NULL);
  if (status != OB_OK) return status;
  return ob_delay_record_all(p, work, end, final, 1);
}
/* Integrate one scheduled interval as ob_runtime_integrate does: Step times,
   input knots and delayed jumps (from the histories at its start, without
   duplicating an existing boundary) split it, and every resulting gap is
   divided into equal pieces no longer than the shortest delay.  The jump
   list lives in the context (its size follows the histories), and
   *used counts the entries written so that they can be cleared. */
static int ob_delay_interval_run(const e_program *p, e_model *work, double start, double finish, size_t *used) {
  double *const jumps = work->delay_jump;
  size_t jump_count = 0;
  int status;
  for (size_t d = 0; d < p->ndelays; ++d) {
    const size_t n = work->delay_count[d];
    const double delay = p->delay_time[d];
    for (size_t j = 0; j <= n; ++j) {
      double candidate;
      if (j + 1 < n) {
        if (ob_delay_t(p, work, d, j) != ob_delay_t(p, work, d, j+1)) continue;
        candidate = ob_delay_t(p, work, d, j) + delay;
      } else if (j == n && n > 0) {
        candidate = work->delay_start[d] + delay;
      } else {
        continue;
      }
      if (!(candidate > start && candidate < finish)) continue;
      int near_boundary;
      status = ob_delay_near(p, start, finish, candidate, delay, jumps, jump_count, &near_boundary);
      if (status != OB_OK) return status;
      if (near_boundary) continue;
      if (jump_count >= p->delay_jumps) return OB_DELAY_OVERFLOW;
      jumps[jump_count++] = candidate;
      *used = jump_count;
    }
  }
  for (size_t i = 1; i < jump_count; ++i) {
    const double value = jumps[i];
    size_t j = i;
    while (j > 0 && jumps[j-1] > value) { jumps[j] = jumps[j-1]; --j; }
    jumps[j] = value;
  }
  double previous = start;
  size_t next_jump = 0;
  int first = 1;
  while (previous < finish) {
    double next = finish;
    for (size_t s = 0; s < p->nsteps; ++s) {
      const double step = p->steps[s];
      if (step > previous && step < next) next = step;
    }
    if (p->ninputs) {
      status = e_next_input_boundary(p, previous, &next);
      if (status != OB_OK) return status;
    }
    while (next_jump < jump_count && jumps[next_jump] <= previous) ++next_jump;
    if (next_jump < jump_count && jumps[next_jump] < next) next = jumps[next_jump];
    if (!isfinite(next) || next <= previous) return OB_BAD_ARGUMENT;
    const double gap = next - previous;
    const double pieces = ceil(gap/(p->solver != 1 && p->ncont ? fmin(p->delay_shortest,p->maxstep) : p->delay_shortest)*(1.0 - 4.0*DBL_EPSILON));
    /* ob_run rejects more than 1e6 segments per scheduled interval gap. */
    if (!(pieces <= 1e6)) return OB_DELAY_SEGMENTS;
    const size_t count = pieces > 1.0 ? (size_t)pieces : 1;
    const double piece = gap/(double)count;
    for (size_t q = 1; q <= count; ++q) {
      const double begin = q == 1 ? previous : previous + (double)(q-1)*piece;
      const double end = q == count ? next : previous + (double)q*piece;
      status = ob_delay_segment(p, work, begin, end, first);
      if (status != OB_OK) return status;
      first = 0;
    }
    previous = next;
  }
  return OB_OK;
}
static int ob_delay_interval(const e_program *p, e_model *work, double start, double finish) {
  size_t used = 0;
  const int status = ob_delay_interval_run(p, work, start, finish, &used);
  /* Scratch is not context state: keep it zero between calls. */
  memset(work->delay_jump, 0, used*sizeof(double));
  return status;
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
        if (p->solver != 1) fire = signal != 0.0 || (m->reset_valid[k] && m->reset_memory[k] != 0.0);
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
  if (p->ndelays) {
    /* Accepted hits record the right limit of each delayed input. */
    const int delay_status = ob_delay_record_all(p, m, time, m->value, 0);
    if (delay_status != OB_OK) return delay_status;
  }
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

/* ob_model_init_inputs (no input provider), on the context in place
   (ob_delay_init with Transport Delays; the caller commits). */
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
  if (p->ndelays) {
    /* ob_delay_init: the core (head, count, base, start) is zero. */
    memset(m->delay_head, 0, p->ndelays * sizeof(size_t));
    memset(m->delay_count, 0, p->ndelays * sizeof(size_t));
    memset(m->delay_base, 0, p->ndelays * sizeof(size_t));
    memset(m->delay_start, 0, p->ndelays * sizeof(double));
  }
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

/* ob_model_step on the context in place (ob_delay_step with Transport
   Delays: the caller commits). */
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
    if (p->ndelays) {
      /* ob_runtime_integrate fixes all boundaries of a scheduled interval at its
         start, from the delay histories recorded so far; ob_delay_interval
         integrates and records the whole interval before the accepted hit. */
      if (!isfinite(end) || end <= start) return OB_BAD_ARGUMENT;
      status = ob_delay_interval(p, m, start, end);
      if (status != OB_OK) return status;
      const int output = end == next_time;
      status = e_process_hits(p, m, end, output, output);
      if (status != OB_OK) return status;
      major_start = end;
      start = end;
      continue;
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
        size_t points;
        double accepted;
        status = e_adaptive_step(p, start, end, m->state, NULL, NULL, 0, &points, &accepted);
        if (status != OB_OK) return status;
        m->integration_steps += accepted;
      } else {
        if (isfinite(p->maxstep)) {
          if ((end-start)/p->maxstep > 1e6) return OB_BAD_ARGUMENT;
          const double limit = fmin(end, start + fmin(p->maxstep, end-start));
          if (end-limit > fmin((limit-start)/16, 8*DBL_EPSILON*fmax(DBL_MIN,fmax(fabs(start),fabs(end))))) end=limit;
          if (!(end>start)) return OB_BAD_ARGUMENT;
        }
        if (p->limited || p->solver != 0) status = e_integrate_limited(p, start, end, m->state, NULL);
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
  if (job->status == OB_OK && p->ndelays) e_delay_commit_init(p, model);
  for (size_t s = 0; s < job->count; ++s) {
    if (s) {
      committed = model->integration_steps;
      job->status = e_step(p, model, job->times[s]);
      if (job->status == OB_OK && p->ndelays) e_delay_commit(p, model);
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

/* ---- diagnostic probe: s = ob_engine_<key> ('probe', x) ----
   The C library on Octave's thread and on a worker thread created exactly
   as ob_accel_launch creates it, for the real double row x: 17 functions
   (sin cos tan asin acos atan sinh cosh tanh exp log log10 sqrt pow(x,3)
   pow(x,10) atan2(x,0.7) hypot(x,0.7), the constants volatile so that the
   compiler can neither fold nor rewrite a call), the rounding mode
   (fegetround) and the MXCSR control bits (x86 and x64: the register
   without its six status flags; -1 elsewhere).  A program with user
   Functions runs on Octave's thread while a per-model file may run on its
   worker; test_ob_engine checks with this entry that both threads give
   the same bits. */
static volatile double e_probe_three = 3.0, e_probe_ten = 10.0, e_probe_other = 0.7;
enum { E_PROBE_FUNCTIONS = 17 };
typedef struct {
  const double *x; size_t count;
  double *values; double round, control;
} e_probe_job;
static void e_probe_run(e_probe_job *job) {
  for (size_t i = 0; i < job->count; ++i) {
    const double a = job->x[i];
    double *out = job->values + E_PROBE_FUNCTIONS*i;
    out[0] = sin(a); out[1] = cos(a); out[2] = tan(a); out[3] = asin(a); out[4] = acos(a);
    out[5] = atan(a); out[6] = sinh(a); out[7] = cosh(a); out[8] = tanh(a); out[9] = exp(a);
    out[10] = log(a); out[11] = log10(a); out[12] = sqrt(a); out[13] = pow(a, e_probe_three);
    out[14] = pow(a, e_probe_ten); out[15] = atan2(a, e_probe_other); out[16] = hypot(a, e_probe_other);
  }
  job->round = (double)fegetround();
#ifdef E_HAVE_MXCSR
  job->control = (double)(_mm_getcsr() & 0xFFC0u);
#else
  job->control = -1.0;
#endif
}
#if defined(_WIN32)
static DWORD WINAPI e_probe_thread(LPVOID job) { e_probe_run((e_probe_job *)job); return 0; }
#elif defined(OB_ACCEL_PTHREAD)
static void *e_probe_thread(void *job) { e_probe_run((e_probe_job *)job); return NULL; }
#endif
/* ob_accel_launch with the probe's thread routine. */
static int e_probe_launch(e_probe_job *job) {
#if defined(_WIN32)
  HANDLE thread = CreateThread(NULL, ob_accel_stack, e_probe_thread, job, STACK_SIZE_PARAM_IS_A_RESERVATION, NULL);
  if (!thread) return 0;
  WaitForSingleObject(thread, INFINITE);
  CloseHandle(thread);
  return 1;
#elif defined(OB_ACCEL_PTHREAD)
  pthread_attr_t attr; pthread_t thread; int ok = 0;
  if (pthread_attr_init(&attr)) return 0;
  if (!pthread_attr_setstacksize(&attr, ob_accel_stack) && !pthread_create(&thread, &attr, e_probe_thread, job)) {
    pthread_join(thread, NULL); ok = 1;
  }
  pthread_attr_destroy(&attr);
  return ok;
#else
  e_probe_run(job); return 1;
#endif
}
static void e_probe(int nlhs, mxArray *plhs[], const mxArray *x) {
  static const char *fields[] = {"main", "worker", "round_main", "round_worker", "control_main", "control_worker"};
  (void)nlhs;
  if (!mxIsDouble(x) || mxIsComplex(x) || mxIsSparse(x) || mxGetNumberOfDimensions(x) != 2 || mxGetM(x) != 1)
    mexErrMsgIdAndTxt("octave_blocks:accelerate", "the probe needs a real double row");
  const size_t count = mxGetN(x);
  mxArray *main_values = mxCreateDoubleMatrix(E_PROBE_FUNCTIONS, count, mxREAL);
  mxArray *worker_values = mxCreateDoubleMatrix(E_PROBE_FUNCTIONS, count, mxREAL);
  e_probe_job main_job = {mxGetPr(x), count, mxGetPr(main_values), 0.0, 0.0};
  e_probe_job worker_job = {mxGetPr(x), count, mxGetPr(worker_values), NAN, NAN};
  e_probe_run(&main_job);
  if (!e_probe_launch(&worker_job)) { mxDestroyArray(worker_values); worker_values = mxCreateDoubleMatrix(0, 0, mxREAL); }
  mxArray *s = mxCreateStructMatrix(1, 1, 6, fields);
  mxSetField(s, 0, "main", main_values);
  mxSetField(s, 0, "worker", worker_values);
  mxSetField(s, 0, "round_main", mxCreateDoubleScalar(main_job.round));
  mxSetField(s, 0, "round_worker", mxCreateDoubleScalar(worker_job.round));
  mxSetField(s, 0, "control_main", mxCreateDoubleScalar(main_job.control));
  mxSetField(s, 0, "control_worker", mxCreateDoubleScalar(worker_job.control));
  plhs[0] = s;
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
      used = 5;
      if (n != 1) e_fail_at("op", pc, "Step needs count 1");
      if (!e_range(r[3], 3, npool)) e_fail_at("op", pc, "Step parameters outside the pool");
      if (r[4] != 0 && r[4] != 1) e_fail_at("op", pc, "invalid Step endpoint flag");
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
      if (r[3] < 1 || r[3] > 10) e_fail_at("op", pc, "unknown binary function");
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
      if (r[3] < 1 || r[3] > 20) e_fail_at("op", pc, "unknown unary function");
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
    case E_DELAY:
      used = 4;
      if (r[3] < 0 || (long long)r[3] >= (long long)p->ndelays) e_fail_at("op", pc, "delay outside the delays");
      if (n != (long long)e_delay(p, (size_t)r[3])[0]) e_fail_at("op", pc, "count must be the delay width");
      break;
    case E_EXTERNAL: {
      used = 4;
      if (r[3] < 0 || (long long)r[3] >= (long long)p->next) e_fail_at("op", pc, "user Function outside the ext table");
      const int *x = p->ext + E_EXT_ROWS*(size_t)r[3];
      if (n != (long long)x[2] * (long long)x[3]) e_fail_at("op", pc, "count must be the Function's output size");
      const int *args = p->ext_args + E_ARG_ROWS*p->arg_start[r[3]];
      for (int k = 0; k < x[1]; ++k)
        e_need_source(written, args[E_ARG_ROWS*k], (long long)args[E_ARG_ROWS*k + 1] * args[E_ARG_ROWS*k + 2], nv, pc);
      break;
    }
    case E_TRANSLATED: {
      used = 6;
      if (n != 1) e_fail_at("op", pc, "a translated Function has one value");
      if (r[3] < 0 || (long long)r[3] >= (long long)p->next) e_fail_at("op", pc, "user Function outside the ext table");
      const int *x = p->ext + E_EXT_ROWS*(size_t)r[3];
      if (x[2] != 1 || x[3] != 1) e_fail_at("op", pc, "a translated Function's output must be 1x1");
      const int *args = p->ext_args + E_ARG_ROWS*p->arg_start[r[3]];
      for (int k = 0; k < x[1]; ++k) {
        if (args[E_ARG_ROWS*k + 1] != 1 || args[E_ARG_ROWS*k + 2] != 1)
          e_fail_at("op", pc, "a translated Function's arguments must be 1x1");
        e_need_source(written, args[E_ARG_ROWS*k], 1, nv, pc);
      }
      if (r[5] < 1 || !e_range(r[4], r[5], (long long)p->nvm)) e_fail_at("op", pc, "VM code outside the vm table");
      /* Simulate the stack: known ops and arguments, no underflow, at most
         E_VM_STACK slots, one value at the end. */
      long long depth = 0;
      for (int i = 0; i < r[5]; ++i) {
        const int *c = p->vm + E_VM_ROWS*((size_t)r[4] + (size_t)i);
        int push = 0, pop = 0;
        switch (c[0]) {
          case V_LIT:
            push = 1;
            if (c[1] < 0 || (long long)c[1] >= (long long)p->npool) e_fail_at("op", pc, "VM literal outside the pool");
            break;
          case V_IN:
            push = 1;
            if (c[1] < 0 || c[1] >= x[1]) e_fail_at("op", pc, "VM input outside the arguments");
            break;
          case V_NEG: pop = 1; push = 1; break;
          case V_CALL1:
            pop = 1; push = 1;
            if (c[1] < 1 || c[1] > 18) e_fail_at("op", pc, "VM function outside 1..18");
            break;
          case V_ADD: case V_SUB: case V_MUL: case V_DIV: case V_POW: case V_MIN: case V_MAX:
          case V_HYPOT: case V_ATAN2:
            pop = 2; push = 1;
            break;
          default:
            e_fail_at("op", pc, "unknown VM op");
        }
        if (c[0] != V_LIT && c[0] != V_IN && c[0] != V_CALL1 && c[1] != 0)
          e_fail_at("op", pc, "unused VM argument is not 0");
        if (depth < pop) e_fail_at("op", pc, "VM stack underflow");
        depth += push - pop;
        if (depth > E_VM_STACK) e_fail_at("op", pc, "VM stack deeper than 256");
      }
      if (depth != 1) e_fail_at("op", pc, "VM code must leave one value");
      break;
    }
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

/* delays: positive widths, an input width of 1 or the width, ranges inside
   the values and the pool, capacities of at least 2 whose ring buffers
   follow each other (the sample and value offsets), at most 2^28 history
   bytes (ob_codegen delay_info's bound, in 64-bit arithmetic), finite
   positive delays and delay_shortest their minimum; sets the history
   storage sizes. */
static void e_validate_delays(e_program *p, const mxArray *delay_time, const mxArray *delay_shortest) {
  const long long nv = (long long)p->nvalues, npool = (long long)p->npool;
  long long samples = 0, values = 0, jumps = 0, bytes = 0, row = 1;
  double shortest = 0.0;
  if (mxGetNumberOfElements(delay_time) != p->ndelays) e_fail("delay_time needs one element per delay");
  if (p->ndelays && mxGetM(delay_time) != 1) e_fail("delay_time must be a row");
  if (mxGetNumberOfElements(delay_shortest) != (p->ndelays ? 1u : 0u))
    e_fail("delay_shortest must have one element exactly when there are delays");
  p->delay_time = mxGetPr(delay_time);
  for (size_t k = 0; k < p->ndelays; ++k) {
    const int *e = e_delay(p, k);
    const long long width = e[0], capacity = e[3];
    if (width < 1 || width > E_VALUE_LIMIT) e_fail_at("delays", k, "width outside 1..2^27");
    if (e[1] != 1 && e[1] != e[0]) e_fail_at("delays", k, "input width must be 1 or the width");
    if (!e_range(e[2], e[1], nv)) e_fail_at("delays", k, "source outside the values");
    if (capacity < 2) e_fail_at("delays", k, "capacity must be at least 2");
    if (!e_range(e[4], width, npool)) e_fail_at("delays", k, "initial value outside the pool");
    if ((long long)e[5] != samples) e_fail_at("delays", k, "sample offset does not follow the capacities");
    if ((long long)e[6] != values) e_fail_at("delays", k, "value offset does not follow the capacities");
    bytes += capacity * (8 * width + 9) + 8 * (capacity / 2 + 1);
    if (bytes > E_HISTORY_LIMIT) e_fail_at("delays", k, "histories exceed 2^28 bytes");
    samples += capacity; values += capacity * width; jumps += capacity / 2 + 1;
    if (width > row) row = width;
    const double time = p->delay_time[k];
    if (!isfinite(time) || !(time > 0.0)) e_fail_at("delay_time", k, "delay must be finite and positive");
    if (k == 0 || time < shortest) shortest = time;
  }
  if (p->ndelays) {
    p->delay_shortest = mxGetPr(delay_shortest)[0];
    if (!(p->delay_shortest == shortest)) e_fail("delay_shortest must be the shortest delay");
  }
  p->delay_samples = (size_t)samples; p->delay_values = (size_t)values;
  p->delay_jumps = (size_t)jumps; p->delay_row = (size_t)row;
}

/* User Functions: ext {block, arity, rows, cols} with a block inside the
   blocks, an arity of at least 1 (the scratch is sized from the widest)
   and a nonnegative output shape; one ext_args
   column {value offset, rows, cols} per argument (host order), each inside
   the values; one valid function name (a letter, then letters, digits or
   underscores, at most 63 characters) per entry in the names cell.  Sets
   arg_start, the C strings of the names and the call scratch. */
static void e_validate_ext(e_program *p, const mxArray *ext, const mxArray *ext_args, const mxArray *names) {
  const long long nv = (long long)p->nvalues;
  long long total = 0, widest = 1;
  p->ext = (const int *)mxGetData(ext); p->next = mxGetNumberOfElements(ext) / E_EXT_ROWS;
  p->ext_args = (const int *)mxGetData(ext_args); p->nargs = mxGetNumberOfElements(ext_args) / E_ARG_ROWS;
  if (!names) e_fail("field names is missing");
  if (!mxIsCell(names)) e_fail("field names must be a cell array of function names");
  if (mxGetNumberOfElements(names) != p->next) e_fail("names needs one function name per ext entry");
  p->arg_start = (size_t *)mxCalloc(p->next ? p->next : 1, sizeof(size_t));
  p->names = (char **)mxCalloc(p->next ? p->next : 1, sizeof(char *));
  for (size_t k = 0; k < p->next; ++k) {
    const int *x = p->ext + E_EXT_ROWS*k;
    if (x[0] < 0 || (long long)x[0] >= (long long)p->nblocks) e_fail_at("ext", k, "block outside the blocks");
    if (x[1] < 1) e_fail_at("ext", k, "arity must be positive");
    if (x[2] < 0 || x[3] < 0) e_fail_at("ext", k, "output shape must be nonnegative");
    p->arg_start[k] = (size_t)total;
    total += x[1];
    if (x[1] > widest) widest = x[1];
  }
  if (total != (long long)p->nargs) e_fail("ext_args needs one column per argument");
  for (size_t k = 0; k < p->nargs; ++k) {
    const int *a = p->ext_args + E_ARG_ROWS*k;
    if (a[1] < 0 || a[2] < 0) e_fail_at("ext_args", k, "argument shape must be nonnegative");
    if (!e_range(a[0], (long long)a[1] * a[2], nv)) e_fail_at("ext_args", k, "argument outside the values");
  }
  for (size_t k = 0; k < p->next; ++k) {
    const mxArray *name = mxGetCell(names, k);
    int valid = name && mxIsChar(name) && mxGetNumberOfDimensions(name) == 2 && mxGetM(name) == 1
                && mxGetN(name) >= 1 && mxGetN(name) <= 63;
    if (valid) {
      p->names[k] = mxArrayToString(name);
      const char *c = p->names[k];
      valid = c && strlen(c) == mxGetN(name)
              && ((c[0] >= 'A' && c[0] <= 'Z') || (c[0] >= 'a' && c[0] <= 'z'));
      for (size_t i = 1; valid && c[i]; ++i)
        valid = (c[i] >= 'A' && c[i] <= 'Z') || (c[i] >= 'a' && c[i] <= 'z') || (c[i] >= '0' && c[i] <= '9')
                || c[i] == '_';
    }
    if (!valid) e_fail_at("names", k, "not a valid function name");
  }
  p->arguments = (const double **)mxCalloc((size_t)widest, sizeof(double *));
  p->slots = (mxArray **)mxCalloc((size_t)widest + 2, sizeof(mxArray *));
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
  const mxArray *delays = e_field(s, "delays", mxINT32_CLASS, E_DELAY_ROWS);
  const mxArray *delay_time = e_field(s, "delay_time", mxDOUBLE_CLASS, 0);
  const mxArray *delay_shortest = e_field(s, "delay_shortest", mxDOUBLE_CLASS, 0);
  const mxArray *ext = e_field(s, "ext", mxINT32_CLASS, E_EXT_ROWS);
  const mxArray *ext_args = e_field(s, "ext_args", mxINT32_CLASS, E_ARG_ROWS);
  const mxArray *names = mxGetField(s, 0, "names");
  const mxArray *vm = e_field(s, "vm", mxINT32_CLASS, E_VM_ROWS);
  const mxArray *folds = e_field(s, "folds", mxDOUBLE_CLASS, E_FOLD_ROWS);
  if (mxGetNumberOfElements(header) != 5) e_fail("header needs 5 elements");
  if (mxGetNumberOfElements(steps) && mxGetM(steps) != 1) e_fail("steps must be a row");
  if (mxGetNumberOfElements(ode) != 3) e_fail("ode needs 3 elements");
  const int *h = (const int *)mxGetData(header);
  if (h[0] != E_FORMAT) e_fail("unknown format");
  if (h[1] != 0 && h[1] != 1 && h[1] != 11 && h[1] != 12 && h[1] != 13 && h[1] != 15)
    e_fail("unknown solver");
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
  p->delays = (const int *)mxGetData(delays); p->ndelays = mxGetNumberOfElements(delays) / E_DELAY_ROWS;
  const double *o = mxGetPr(ode);
  p->reltol = o[0]; p->abstol = o[1]; p->maxstep = o[2];
  if (!isfinite(p->reltol) || !(p->reltol > 0.0)) e_fail("reltol must be finite and positive");
  if (!isfinite(p->abstol) || !(p->abstol > 0.0)) e_fail("abstol must be finite and positive");
  if (!(p->maxstep > 0.0)) e_fail("maxstep must be positive");
  for (size_t k = 0; k < p->nsteps; ++k) if (!isfinite(p->steps[k])) e_fail_at("steps", k, "not finite");
  /* Input tables before the ops: E_INPUT records read the input buffer. */
  e_validate_inputs(p);
  /* Delays before the ops: E_DELAY records name delays. */
  e_validate_delays(p, delay_time, delay_shortest);
  /* User Functions before the ops: E_EXTERNAL records name them. */
  e_validate_ext(p, ext, ext_args, names);
  /* translate_functions: the VM code before the ops (E_TRANSLATED records
     run it), and the constant powers checked before a run. */
  p->vm = (const int *)mxGetData(vm); p->nvm = mxGetNumberOfElements(vm) / E_VM_ROWS;
  p->folds = mxGetPr(folds); p->nfolds = mxGetNumberOfElements(folds) / E_FOLD_ROWS;
  for (size_t k = 0; k < p->nfolds; ++k) {
    const double *f = p->folds + E_FOLD_ROWS*k;
    if (f[0] != 1.0) e_fail_at("folds", k, "unknown function (1 is the translated power)");
    if (isnan(f[1]) || isnan(f[2]) || isnan(f[3])) e_fail_at("folds", k, "NaN operand or value");
  }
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
    /* 0 when min (periods) / 16 underflows: the per-model C prints 0 and
       ob_time_close then accepts equal times only. */
    if (!isfinite(p->close) || !(p->close >= 0.0)) e_fail("close must be finite and nonnegative");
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
     f1, the input buffer, the delay segment values seg_initial and
     seg_final, the ode45 delay adapter's point_values, point_state and
     point_y, and ob_delay_record's row; hit (per block) and saturated (per
     state).  ode_points: OB_ODE_POINT_STORAGE, the accepted-point scratch
     of ode45 with Transport Delays and continuous states (ob_codegen
     ode_points = max (capacity)). */
  const size_t nn = p->ode_count ? p->ode_count : 1;
  const size_t ni = p->input_count ? p->input_count : 1;
  p->ode_points = 0;
  if (p->solver == 1 && p->ndelays && p->ncont)
    for (size_t k = 0; k < p->ndelays; ++k)
      if ((size_t)e_delay(p, k)[3] > p->ode_points) p->ode_points = (size_t)e_delay(p, k)[3];
  const size_t extra = p->solver == 15 ? p->storage : 0;
  double *arena = (double *)mxCalloc(6*p->nvalues + 8*p->storage + 2*extra + 15*nn + ni + p->delay_row + E_VM_STACK,
                                      sizeof(double));
  p->rhs_v = arena; p->out_v = p->rhs_v + p->nvalues; p->probe_v = p->out_v + p->nvalues;
  p->probe_state = p->probe_v + p->nvalues;
  p->k1 = p->probe_state + p->storage; p->k2 = p->k1 + p->storage; p->k3 = p->k2 + p->storage;
  p->k4 = p->k3 + p->storage; p->k5 = p->k4 + p->storage; p->k6 = p->k5 + extra;
  p->stage = p->k6 + extra; p->ode_state = p->stage + p->storage;
  p->ode = p->ode_state + p->storage;
  p->input = p->ode + 14*nn;
  p->seg_initial = p->input + ni; p->seg_final = p->seg_initial + p->nvalues;
  p->point_values = p->seg_final + p->nvalues; p->point_state = p->point_values + p->nvalues;
  p->point_y = p->point_state + p->storage; p->row = p->point_y + nn;
  p->vm_stack = p->row + p->delay_row;
  p->hit = (unsigned char *)mxCalloc(p->nblocks + p->storage, 1);
  p->saturated = p->hit + p->nblocks;
}

void mexFunction(int nlhs, mxArray *plhs[], int nrhs, const mxArray *prhs[]) {
  const int outputs = nlhs > 1 ? nlhs : 1;
  if (nrhs == 2 && mxIsChar(prhs[0])) {
    char entry[8] = "";
    if (mxGetString(prhs[0], entry, sizeof(entry)) != 0 || strcmp(entry, "probe") != 0)
      mexErrMsgIdAndTxt("octave_blocks:accelerate", "unknown engine entry (expected 'probe')");
    e_probe(nlhs, plhs, prhs[1]);
    return;
  }
  if (nrhs != 2 && nrhs != 3)
    mexErrMsgIdAndTxt("octave_blocks:accelerate", "expected a program, a nonempty real double time vector "
                      "and, for a program with user Functions, the call helper");
  e_program p;
  memset(&p, 0, sizeof(p));
  e_load(&p, prhs[0]);
  if (!mxIsDouble(prhs[1]) || mxIsComplex(prhs[1]) || mxIsSparse(prhs[1])
      || mxGetNumberOfElements(prhs[1]) == 0)
    mexErrMsgIdAndTxt("octave_blocks:accelerate", "expected a nonempty real double time vector");
  /* The helper (ob_accelerate_call) comes exactly with user Functions. */
  if ((nrhs == 3) != (p.next > 0))
    mexErrMsgIdAndTxt("octave_blocks:accelerate", p.next ? "a program with user Functions needs the call helper"
                      : "a program without user Functions takes no call helper");
  if (nrhs == 3 && !mxIsFunctionHandle(prhs[2]))
    mexErrMsgIdAndTxt("octave_blocks:accelerate", "the call helper must be a function handle");
  const size_t count = mxGetNumberOfElements(prhs[1]);
  mxArray *results[8];
  results[0] = mxCreateDoubleMatrix(p.nvalues, count, mxREAL);
  results[1] = mxCreateDoubleMatrix(p.nclocks, count, mxREAL);
  /* The context: state, pending, tick, value and reset memory, the delay
     starts, histories and jump scratch and the ode45 accepted points;
     flags (pending, reset, delay left limits); the delay ring positions. */
  e_model model;
  memset(&model, 0, sizeof(model));
  const size_t resets = p.nresets ? p.nresets : 1;
  const size_t delays = p.ndelays ? p.ndelays : 1;
  double *buffers = (double *)mxCalloc(2*p.storage + p.nblocks + p.nvalues + resets + delays + p.delay_samples
                                       + p.delay_values + p.delay_jumps + p.ode_points*(1 + p.ode_count),
                                       sizeof(double));
  unsigned char *flags = (unsigned char *)mxCalloc(p.nblocks + resets + p.delay_samples, 1);
  size_t *positions = (size_t *)mxCalloc(3*delays, sizeof(size_t));
  model.state = buffers; model.pending = model.state + p.storage;
  model.tick = model.pending + p.storage; model.value = model.tick + p.nblocks;
  model.reset_memory = model.value + p.nvalues;
  model.delay_start = model.reset_memory + resets; model.delay_t = model.delay_start + delays;
  model.delay_u = model.delay_t + p.delay_samples; model.delay_jump = model.delay_u + p.delay_values;
  model.ode_t = model.delay_jump + p.delay_jumps; model.ode_y = model.ode_t + p.ode_points;
  model.pending_valid = flags; model.reset_valid = flags + p.nblocks;
  model.delay_left = model.reset_valid + resets;
  model.delay_head = positions; model.delay_count = positions + delays; model.delay_base = positions + 2*delays;
  p.model = &model;
  ob_accel_job job;
  job.program = &p; job.model = &model;
  job.times = mxGetPr(prhs[1]); job.count = count;
  job.values = mxGetPr(results[0]); job.ticks = mxGetPr(results[1]);
  job.status = OB_OK; job.failed = 0; job.steps = 0.0;
  const char *message = "";
  double call = 0.0;
  ob_accel_host host;
  memset(&host, 0, sizeof(host));
  /* Constant powers of translated expressions that GCC may evaluate
     exactly in the per-model C (ob_engine_program exact_power): this C
     library must return the same bits, or nothing runs (status 11, call
     the one-based fold row, message the library's value). */
  char fold_message[64] = "";
  size_t fold_failed = 0;
  for (size_t k = 0; k < p.nfolds && !fold_failed; ++k) {
    const double *f = p.folds + E_FOLD_ROWS*k;
    const double value = ob_tr_pow(f[1], f[2]);
    if (memcmp(&value, f + 3, sizeof(double)) != 0) {
      fold_failed = k + 1;
      snprintf(fold_message, sizeof(fold_message), "%.17g", value);
    }
  }
  if (fold_failed) {
    job.status = OB_FOLD_MISMATCH;
    message = fold_message; call = (double)fold_failed;
  } else if (p.next) {
    /* User Functions: Octave's thread, as the gateway's main-thread case
       (every buffer is on the heap, so the run needs no large stack).
       Under the trap flag a failing call returns instead of unwinding
       through the simulation. */
    host.helper = prhs[2]; host.program = &p;
    p.host = &host;
    mexSetTrapFlag(1);
    ob_accel_run(&job);
    if (host.failed) { message = host.message; call = (double)host.failed; }
  } else if (!ob_accel_launch(&job)) { job.status = -1; job.failed = 1; }
  mxFree(buffers);
  mxFree(flags);
  mxFree(positions);
  mxFree(p.rhs_v);
  mxFree(p.hit);
  results[2] = mxCreateDoubleScalar((double)job.status);
  results[3] = mxCreateDoubleScalar((double)job.failed);
  results[4] = mxCreateDoubleScalar(job.steps);
  results[5] = mxCreateString(message);
  results[6] = mxCreateDoubleScalar(call);
  for (size_t k = 0; k < p.next; ++k) mxFree(p.names[k]);
  mxFree(p.names);
  mxFree(p.arg_start);
  mxFree((void *)p.arguments);
  mxFree(p.slots);
  results[7] = mxCreateDoubleMatrix(0, 5, mxREAL);
  /* Octave provides only max (nlhs, 1) output slots. */
  for (int k = 0; k < 8; ++k) {
    if (k < outputs) plhs[k] = results[k];
    else mxDestroyArray(results[k]);
  }
}
/* OB_ENGINE_SOURCE_END */
%}
