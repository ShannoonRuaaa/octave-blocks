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

function lines = ob_c_ode_adapter (o, solver)
  % Shared state packing, derivatives and history recording for adaptive C solvers.
  lines = {'/* SPDX-License-Identifier: GPL-3.0-or-later', ...
           ' * Copyright (C) 2006-2026 The Octave Project Developers', ...
           ' * Copyright (C) 2026 Shannon Ruan', ...
           ' * Adaptive solver interface adapted from GNU Octave 11.3.0.', ...
           ' * Redistribute/modify under GPL version 3 or later; no warranty.', ...
           ' * Include the GNU GPL text (COPYING) when distributing this code.', ...
           ' * https://www.gnu.org/licenses/gpl-3.0.html */'};
  shared = isfield (o, 'shared_rhs');
  % Packed solver vector <-> context state (continuous blocks in id order,
  % elements in column order; the norms and products are per component).
  add ('static void ob_ode_scatter(double *state, const double *y) {');
  offset = 0;
  for e = o.entries
    add (sprintf ('  memcpy(state + %d, y + %d, %d * sizeof(double));', e.state, offset, e.size));
    offset += e.size;
  endfor
  add ('}', 'static void ob_ode_gather(const double *state, double *y) {');
  offset = 0;
  for e = o.entries
    add (sprintf ('  memcpy(y + %d, state + %d, %d * sizeof(double));', offset, e.state, e.size));
    offset += e.size;
  endfor
  add ('}');
  if (any ([o.entries.limited]))
    % clamp_states: min (max (x, lower), upper) with Octave's tie choices.
    add ('static void ob_ode_clamp(double *y) {', '  (void)y;');
    offset = 0;
    for e = o.entries
      if (e.limited)
        add (sprintf ('  for (size_t i = 0; i < %d; ++i) {', e.size), ...
             sprintf ('    const double clipped = y[%d + i] >= lo%d[i] ? y[%d + i] : lo%d[i];', offset, e.id, offset, e.id), ...
             sprintf ('    y[%d + i] = clipped <= hi%d[i] ? clipped : hi%d[i];', offset, e.id, e.id), '  }');
      endif
      offset += e.size;
    endfor
    add ('}');
  endif
  if (shared)
    add (o.shared_rhs{:});
  else
    emit_flat_rhs ();
  endif
  if (any (strcmp (o.solver, {'ode45', 'ode23'})) || isfield (o, 'event_search'))
    add ('static double ob_ode_eps(double x) {', ...
       '  int exponent;', '  x = fabs(x);', ...
       '  if (x < DBL_MIN) return 4.9406564584124654e-324;', ...
       '  frexp(x, &exponent);', '  return ldexp(1.0, exponent - 53);', '}');
  endif
  lines = [lines solver];
  if (o.delays && isfield (o,'command_mesh') && o.command_mesh)
    % The command controller writes accepted samples directly to history.
    add ('static int ob_integrate(ob_model *model, double start, double end, double *state, const double *initial) {', ...
         '  size_t points = 0; double steps = 0; (void)initial;', ...
         '  int status = ob_adaptive_step(model, start, end, state, NULL, NULL, 0, &points, &steps);');
    if (o.count_steps), add ('  if (status == OB_OK) model->integration_steps += steps;'); endif
    add ('  return status;', '}');
  elseif (o.delays)
    % Same signature as the RK4 integrator called by ob_delay_segment.
    add ('/* One delay segment: integrate, then record every accepted interior point', ...
         '   (right limits, in order) after the whole segment, as ob_run does. */', ...
         'static int ob_integrate(ob_model *model, double start, double end, double *state, const double *initial) {', ...
         '  size_t points = 0;', '  double steps = 0.0;', '  (void)initial;', ...
         '  int status = ob_adaptive_step(model, start, end, state, model->ode_t, model->ode_y, OB_ODE_POINT_STORAGE, &points, &steps);');
    if (o.count_steps), add ('  if (status == OB_OK) model->integration_steps += steps;'); endif
    add ('  for (size_t p = 0; status == OB_OK && p + 1 < points; ++p) {', ...
         '    if (model->ode_t[p] <= start || model->ode_t[p] >= end || model->ode_t[p] == model->ode_t[p+1]) continue;', ...
         '    double sample[OB_STATE_STORAGE], values[OB_VALUE_COUNT], y[OB_ODE_COUNT];', ...
         '    memcpy(sample, model->state, sizeof(sample));', ...
         '    memcpy(y, model->ode_y + p * OB_ODE_COUNT, sizeof(y));');
    if (any ([o.entries.limited])), add ('    ob_ode_clamp(y);'); endif
    add ('    ob_ode_scatter(sample, y);', ...
         '    status = ob_eval(model, model->ode_t[p], sample, values, 0, NULL, NULL);', ...
         '    if (status == OB_OK) status = ob_delay_record_all(model, model->ode_t[p], values, 0);', ...
         '  }', ...
         '  /* Scratch is not context state: keep it zero between calls. */', ...
         '  if (points > OB_ODE_POINT_STORAGE) points = OB_ODE_POINT_STORAGE;', ...
         '  memset(model->ode_t, 0, points * sizeof(double));', ...
         '  memset(model->ode_y, 0, points * OB_ODE_COUNT * sizeof(double));', ...
         '  return status;', '}');
  endif

  function emit_flat_rhs ()
    side = 'left ? 1 : -1';
    clamp_lines = {'  const int left = time >= end;', '  if (left) time = end;'};
    % Automatic ode45 reads the table at the trial time, even past a
    % located zero_after endpoint (left_boundary = Inf in ob_runtime_integrate).
    % A periodic hold still updates only on its own clock.
    if (isfield (o,'command_mesh') && o.command_mesh)
      side = '0';
      if (isfield (o,'command_jumps') && o.command_jumps)
        clamp_lines = {'  (void)end;'};
      endif
    endif
    add ('/* adaptive_rhs: derivatives at (time, y), other states from base. */', ...
         'static int ob_ode_rhs(const ob_model *model, double time, double end, const double *base, const double *y, double *dy) {', ...
         '  double state[OB_STATE_STORAGE], v[OB_VALUE_COUNT];', ...
         '  memcpy(state, base, sizeof(state));', '  ob_ode_scatter(state, y);', ...
         clamp_lines{:}, ...
         ['  const int status = ob_eval(model, time, state, v, ' side ', NULL, NULL);'], ...
         '  if (status != OB_OK) return status;');
    offset = 0;
    for e = o.entries
      if (! e.limited)
        add (sprintf ('  memcpy(dy + %d, v + %d, %d * sizeof(double));', offset, e.source, e.size));
      else
        % A saturated output stops integrating outward; a nonzero level
        % reset holds the state (ob_runtime_integrate derivatives).
        add (sprintf ('  for (size_t i = 0; i < %d; ++i) {', e.size), ...
             sprintf ('    const double rate = v[%d + i], output = v[%d + i];', e.source, e.output), ...
             sprintf ('    dy[%d + i] = (output >= hi%d[i] && rate > 0.0) || (output <= lo%d[i] && rate < 0.0) ? 0.0 : rate;', offset, e.id, e.id), ...
             '  }');
        if (e.level)
          add (sprintf ('  if (v[%d] != 0.0)', e.reset), ...
               sprintf ('    for (size_t i = 0; i < %d; ++i) dy[%d + i] = 0.0;', e.size, offset));
        endif
      endif
      offset += e.size;
    endfor
    add ('  return OB_OK;', '}');
  endfunction

  function add (varargin)
    lines = [lines varargin];
  endfunction
endfunction
