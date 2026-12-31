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

function [times, solution, control] = ob_dormand_prince (fcn, t0, tf, x0, reltol, abstol, maxstep, monitor = [], control = [], method = "ode45")
  % ode45 (fcn, [t0 tf], x0, odeset ('RelTol', reltol, 'AbsTol', abstol,
  % 'MaxStep', maxstep, 'Refine', 1, 'OutputFcn', monitor)) of Octave 11.3,
  % without its per-call option handling.
  %
  % Octave's ode45 runs odedefaults, odeset (inputParser), rmfield and
  % odemergeopts (validateattributes) on every call: about 5 ms, once per
  % solver segment, which dominated adaptive runs with short output
  % intervals.  This is the same algorithm with the same arithmetic, written
  % out for the one configuration the engine uses: a two-element time span,
  % scalar double tolerances, no events, mass matrix or NonNegative, normal
  % (not norm) error control and Refine 1.  The expressions below are those
  % of ode45, starting_stepsize, integrate_adaptive (with kahan),
  % runge_kutta_45_dorpri and AbsRel_norm, in the same order and with the
  % same operand shapes, so every value is bit-identical, every right-hand
  % side is called with the same arguments in the same order, and accepted
  % steps reach the monitor (as OutputFcn (t, x, [])) exactly as before.
  % The 'init' and 'done' OutputFcn calls are not made: the engine's
  % monitors ignore every call with a flag.
  %
  % The interpreter uses it on every Octave version, so interpreted ode45
  % runs follow the same algorithm as exported and accelerated C
  % (ob_c_ode45_lines) whatever ode45 the installed Octave has;
  % test_ob_ode45_agreement checks the three against each other on each
  % tested Octave version (doc/VALIDATION.md).
  % Returns times (column) and solution (one row per time) like ode45's
  % [t, y] outputs.
  persistent a45 = [0           0          0           0        0          0;
                    1/5         0          0           0        0          0;
                    3/40        9/40       0           0        0          0;
                    44/45      -56/15      32/9        0        0          0;
                    19372/6561 -25360/2187 64448/6561 -212/729  0          0;
                    9017/3168  -355/33     46732/5247  49/176  -5103/18656 0];
  persistent b45 = [0, 1/5, 3/10, 4/5, 8/9, 1, 1];
  persistent c45 = [35/384, 0, 500/1113, 125/192, -2187/6784, 11/84];
  persistent c45_prime = [5179/57600, 0, 7571/16695, 393/640, ...
                          -92097/339200, 187/2100, 1/40];
  persistent a23 = [0   0   0;
                    1/2 0   0;
                    0   3/4 0];
  persistent b23 = [0, 1/2, 3/4, 1];
  persistent c23 = [2/9, 1/3, 4/9];
  persistent c23_prime = [7/24, 1/4, 1/3, 1/8];
  if (strcmp (method, "ode23"))
    a = a23; b = b23; c = c23; c_prime = c23_prime;
    order = 3;
    is_ode23 = true;
  else
    a = a45; b = b45; c = c45; c_prime = c45_prime;
    order = 5;
    is_ode23 = false;
  endif
  if (! isempty (control))
    [times, solution, control] = simulink_policy (fcn, t0, tf, x0(:), reltol, abstol, maxstep, control, a, b, c, order);
    return;
  endif
  have_monitor = ! isempty (monitor);
  x0 = x0(:);
  dir = sign (tf - t0);

  % ode45: InitialStep = direction * starting_stepsize (...).
  d0 = abs_rel_norm (x0, x0, abstol, reltol, zeros (size (x0)));
  y = fcn (t0, x0);
  d1 = abs_rel_norm (y, y, abstol, reltol, zeros (size (y)));
  if (d0 < 1e-5 || d1 < 1e-5)
    h0 = 1e-6;
  else
    h0 = .01 * (d0 / d1);
  endif
  x1 = x0 + h0 * y;
  yh = fcn (t0+h0, x1);
  d2 = (1 / h0) * abs_rel_norm (yh - y, yh - y, abstol, reltol, zeros (size (yh - y)));
  if (max (d1, d2) <= 1e-15)
    h1 = max (1e-6, h0 * 1e-3);
  else
    h1 = (1e-2 / max (d1, d2)) ^(1 / (order+1));
  endif
  dt = dir * min (100 * h0, h1);

  % integrate_adaptive with Refine 1.
  t_old = t0; last_accepted = t0;
  x_old = x0;
  output_t = zeros (1, 64); output_t(1) = t0;
  output_x = zeros (numel (x0), 64); output_x(:, 1) = x0;
  dt = dir * min (abs (dt), maxstep);
  comp = 0.0;
  facmin = 0.8;
  facmax = 1.5;
  fac = 0.38^(1/(order+1));
  unhandledtermination = true;
  ireject = 0;
  k_vals = [];
  iout = 1;
  while (dir * t_old < dir * tf)
    % kahan (t_old, comp, dt)
    kahan_y = dt - comp;
    t_new = t_old + kahan_y;
    comp = (t_new - t_old) - kahan_y;
    % runge_kutta_45_dorpri (fcn, t_old, x_old, dt, options, k_vals, t_new)
    s = t_old + dt * b;
    cc = dt * c;
    aa = dt * a;
    if (is_ode23)
      k = zeros (rows (x_old), 4);
      if (! isempty (k_vals))
        k(:,1) = k_vals(:,end);
      else
        k(:,1) = fcn (t_old, x_old);
      endif
      k(:,2) = fcn (s(2), x_old + k(:,1)   * aa(2, 1).'  );
      k(:,3) = fcn (s(3), x_old + k(:,1:2) * aa(3, 1:2).');
      x_new = x_old + k(:,1:3) * cc(:);
      k(:,4) = fcn (t_new, x_new);
    else
      k = zeros (rows (x_old), 7);
      if (! isempty (k_vals))
        k(:,1) = k_vals(:,end);
      else
        k(:,1) = fcn (t_old, x_old);
      endif
      k(:,2) = fcn (s(2), x_old + k(:,1)   * aa(2, 1).'  );
      k(:,3) = fcn (s(3), x_old + k(:,1:2) * aa(3, 1:2).');
      k(:,4) = fcn (s(4), x_old + k(:,1:3) * aa(4, 1:3).');
      k(:,5) = fcn (s(5), x_old + k(:,1:4) * aa(5, 1:4).');
      k(:,6) = fcn (s(6), x_old + k(:,1:5) * aa(6, 1:5).');
      x_new = x_old + k(:,1:6) * cc(:);
      k(:,7) = fcn (t_new, x_new);
    endif
    cc_prime = dt * c_prime;
    x_est = x_old + k * cc_prime(:);
    err = abs_rel_norm (x_new, x_old, abstol, reltol, x_est);
    if (err <= 1)
      ireject = 0;
      last_accepted = t_new;
      iout += 1;
      if (iout > columns (output_x))
        % Double both buffers (trimmed after the loop) instead of growing one column per step.
        output_x(:, 2 * iout) = 0;
        output_t(2 * iout) = 0;
      endif
      output_x(:, iout) = x_new;
      output_t(iout) = t_new;
      if (have_monitor && monitor (output_t(iout), output_x(:, iout), []))
        unhandledtermination = false;
        break;
      endif
      t_old = t_new;
      x_old = x_new;
      k_vals = k;
    else
      ireject += 1;
      if (ireject >= 5_000)
        error (["integrate_adaptive: Solving was not successful. ", ...
                " The iterative integration loop exited at time", ...
                " t = %f before the endpoint at tend = %f was reached. ", ...
                " This happened because the iterative integration loop", ...
                " did not find a valid solution at this time stamp. ", ...
                " Try to reduce the value of 'InitialStep' and/or", ...
                " 'MaxStep' with the command 'odeset'.\n"],
               t_old, tf);
      endif
    endif
    err += eps;
    dt *= min (facmax, max (facmin, fac * (1 / err)^(1 / (order + 1))));
    dt = dir * min (abs (dt), maxstep);
    if (! (abs (dt) > eps (last_accepted)))
      break;
    endif
    dt = dir * min (abs (dt), abs (tf - t_old));
  endwhile
  if (dir * last_accepted < dir * tf && unhandledtermination)
    warning ("integrate_adaptive:unexpected_termination",
             [" Solving was not successful. ", ...
              " The iterative integration loop exited at time", ...
              " t = %f before the endpoint at tend = %f was reached. ", ...
              " This may happen if the stepsize becomes too small. ", ...
              " Try to reduce the value of 'InitialStep'", ...
              " and/or 'MaxStep' with the command 'odeset'."],
             last_accepted, tf);
  endif
  times = output_t(1:iout).';
  solution = output_x(:, 1:iout).';
endfunction

function [times, solution, state] = simulink_policy (rhs, t, finish, x, rel, absolute, bound, state, a, b, c, order)
  % Retarded equations use linear history at accepted steps. The initial
  % step follows the scaled slope. Rejected steps must never enter history.
  [e, dense, retry_floor] = ob_command_tableau (order, isfield (state,'single_step'));
  last = numel (e);
  exponent = 1 / order;
  output_t = zeros (1, 64); output_t(1) = t;
  output_x = zeros (numel (x), 64); output_x(:, 1) = x;
  iout = 1;
  k = zeros (numel (x), last);
  k(:,1) = rhs (t, x);
  if (! isfield (state, 'step'))
    state.scale = max (abs (x), absolute / rel);
    slope = max (abs (k(:,1)) ./ state.scale);
    state.step = bound;
    if (slope > 0), state.step = min (bound, 0.8 * rel^exponent / slope); endif
  endif
  rejected = false;
  horizon = finish;
  if (isfield (state, 'horizon')), horizon = state.horizon; endif
  watching = isfield (state,'guard');
  if (watching)
    state.crossed = false;
    initial_sign = state.guard (t,x);
  endif
  while (t < finish)
    if (isfield (state, 'align_hits')), state.trial = min (state.step, bound); endif
    h = min ([state.step, bound, horizon-t]);
    if (isfield (state, 'align_hits') && ! rejected && horizon-t <= 1.1*h ...
        && horizon-t <= bound + min (bound/16, 8*eps (max (abs ([horizon t])))))
      % Avoid a short residual step just before a scheduled hit. The
      % enlarged trial must still pass the local error test. Allow for
      % roundoff when an integer number of MaxSteps reaches the hit.
      h = horizon-t;
    endif
    if (! (t + h > t) || iout > 1e6)
      error ('ob_run: adaptive command solver cannot advance at %.17g', t);
    endif
    % Accumulate in stage order like the compiled command solver.
    % BLAS dot kernels may fuse products or reorder sums depending on
    % the CPU, changing the next trial time after cancellation.
    for s = 2:last-1
      increment = sum (k(:,1:s-1) .* a(s,1:s-1), 2);
      k(:,s) = rhs (t + b(s)*h, x + h*increment);
    endfor
    y = x + h*sum (k(:,1:last-1) .* c, 2);
    k(:,last) = rhs (t+h, y);
    scale = max (state.scale, abs (y));
    err = max (abs (h*sum (k .* e, 2)) ./ scale) / rel;
    if (! isfinite (err) || any (! isfinite (y)))
      error ('ob_run: nonfinite adaptive command solver stage at %.17g', t);
    endif
    factor = 0.8 / max (err, realmin ())^exponent;
    if (err > 1)
      if (rejected), state.step = h / 2;
      else state.step = h * max (retry_floor, factor); endif
      rejected = true;
      continue;
    endif
    if (watching || (horizon > finish && t+h > finish))
      % Discard the unused part of the trial at a located event.
      stop = min (finish,t+h);
      if (stop < t+h)
        z = (stop-t)/h;
        y = x + h * (k * (dense * [z; z^2; z^3; z^4]));
      endif
      if (watching)
        lo = t; hi = stop;
        if (! isempty (state.turns))
          for z = state.turns (t,h,x,h*(k*dense))
            probe = t+h*z;
            if (probe <= lo || probe >= stop), continue; endif
            candidate = x + h * (k * (dense * [z; z^2; z^3; z^4]));
            if (any (state.guard (probe,candidate) != initial_sign))
              hi = probe; y = candidate;
              break;
            endif
            lo = probe;
          endfor
        endif
      endif
      if (watching && (hi < stop || any (state.guard (stop,y) != initial_sign)))
        % Bisect all controls together. Keep the first changed side so
        % the scheduler sees the new sign even for an inexact root.
        while (hi-lo > 8*eps (max (abs ([t stop]))))
          mid = lo + (hi-lo)/2;
          z = (mid-t)/h;
          candidate = x + h * (k * (dense * [z; z^2; z^3; z^4]));
          if (any (state.guard (mid,candidate) != initial_sign))
            hi = mid; y = candidate;
          else
            lo = mid;
          endif
        endwhile
        if (isfield (state,'single_step'))
          % Delay feedback needs an incoming history sample before the
          % subsystem changes. Keep both sides within the accepted trial.
          gap = 64 * eps (max (abs ([lo hi])));
          if (lo-t > gap && hi-lo <= gap)
            z = (lo-t)/h;
            iout += 1;
            output_t(iout) = lo;
            output_x(:,iout) = x + h * (k * (dense * [z; z^2; z^3; z^4]));
            after = min (stop,lo+gap);
            if (after > hi)
              z = (after-t)/h;
              candidate = x + h * (k * (dense * [z; z^2; z^3; z^4]));
              if (isequal (state.guard (after,candidate),state.guard (hi,y)))
                hi = after; y = candidate;
              endif
            endif
          endif
          if (hi < finish), state.last_crossing = hi; endif
        endif
        stop = hi;
        state.crossed = true;
        state.step = h;
      endif
      if (stop < t+h || (watching && state.crossed))
        iout += 1;
        if (iout > columns (output_x))
          output_x(:, 2 * iout) = 0;
          output_t(2 * iout) = 0;
        endif
        output_t(iout) = stop; output_x(:, iout) = y;
        times = output_t(1:iout).'; solution = output_x(:, 1:iout).';
        state.scale = max (state.scale, abs (y));
        state.trial = h;
        return;
      endif
    endif
    if (isfield (state, 'gate') && (state.gate (t) || state.gate (t+h)))
      % A level reset acts at the first accepted point on entry and
      % release. A reset invalidates the cached endpoint derivative.
      y = state.initial;
      k(:,last) = rhs (t+h, y);
      scale = max (state.scale, abs (y));
    endif
    t += h; x = y; k(:,1) = k(:,last);
    iout += 1;
    if (iout > columns (output_x))
      output_x(:, 2 * iout) = 0;
      output_t(2 * iout) = 0;
    endif
    output_t(iout) = t; output_x(:, iout) = x;
    state.scale = scale;
    if (rejected), state.step = h;
    else state.step = h * min (5, factor); endif
    if (isfield (state,'last_crossing'))
      % Limit regrowth after a crossing until the next scheduled hit.
      % A requested output ends recovery even if it cuts a trial short.
      elapsed = t-state.last_crossing;
      if (t >= finish || elapsed >= bound)
        state = rmfield (state,'last_crossing');
      else
        state.step = min (state.step, elapsed);
      endif
    endif
    if (isfield (state, 'recovery'))
      % After a located jump the first two trials use the saved size.
      % Double the cap thereafter until the normal step bound takes over.
      state.step = min (state.step, state.recovery);
      state.recovery *= 2;
      if (state.recovery >= bound), state = rmfield (state, 'recovery'); endif
    endif
    if (isfield (state,'single_step')), break; endif
    rejected = false;
  endwhile
  times = output_t(1:iout).';
  solution = output_x(:, 1:iout).';
endfunction

function retval = abs_rel_norm (x, x_old, AbsTol, RelTol, y)
  % AbsRel_norm without NormControl.
  sc = max (AbsTol(:), RelTol .* max (abs (x), abs (x_old)));
  retval = max (abs (x - y) ./ sc);
endfunction
