function options = ob_solver_options (input = struct ())
  % Normalize and validate supported solver settings without allocating a grid.
  if (! isstruct (input) || ! isscalar (input))
    error ("ob_solver_options: solver options must be a scalar struct");
  endif
  % accelerate: false (interpreted), true (compiled C through ob_accelerate;
  % an error if the model is outside the C subset), 'auto' (compiled when
  % supported, otherwise interpreted) or, from 1.1.0 (opt-in), 'octave': a
  % generated model-specific Octave loop whose results are bit-identical to
  % the interpreted run (ob_octave_codegen; it never compiles C), or, from
  % 1.1.0 (opt-in), 'engine': like true, but run by a precompiled, model-
  % independent engine MEX (built once per installation) whose results are
  % bit-identical to true's; models outside its subset raise the error true
  % raises for unsupported models.  See CODEGEN.md and RUNTIME.md.  Other
  % values (the strings are case-sensitive) raise octave_blocks:InvalidOption.
  % translate_functions (1.1.0, opt-in): true lets accelerated runs compile
  % simple user Functions to C instead of calling Octave (ob_accelerate).
  % It comes last, so the fields of earlier releases keep their order, and
  % the normalized struct holds it only when it is true (below).
  options = struct ("solver", "rk4", "reltol", 1e-6, "abstol", 1e-9, "maxstep", Inf, ...
                    'zero_crossings', false, 'accelerate', false, 'translate_functions', false, ...
                    'log_signals', 'all', 'fixed_step_codegen', false);
  fields = fieldnames (input);
  for k = 1:numel (fields)
    name = fields{k};
    if (! isfield (options, name))
      error ("ob_solver_options: unknown option '%s'", name);
    endif
    options.(name) = input.(name);
  endfor
  if (! ischar (options.solver) || rows (options.solver) != 1 ...
      || ! any (strcmp (options.solver, {"rk4", "ode1", "ode2", "ode3", "ode5", "ode23", "ode45", "ode15s"})))
    error ("ob_solver_options: solver must be rk4, ode1, ode2, ode3, ode5, ode23, ode45, or ode15s");
  endif
  for name = {"reltol", "abstol", "maxstep"}
    value = options.(name{1});
    if (! isnumeric (value) || ! isscalar (value) || ! isreal (value) ...
        || isnan (value) || value <= 0 ...
        || (! strcmp (name{1}, "maxstep") && ! isfinite (value)))
      error ("ob_solver_options: %s must be a positive real scalar", name{1});
    endif
  endfor
  if ((! islogical (options.zero_crossings) && ! isnumeric (options.zero_crossings)) ...
      || ! isreal (options.zero_crossings) || ! isscalar (options.zero_crossings) ...
      || ! any (options.zero_crossings == [0 1]))
    error ('ob_solver_options: zero_crossings must be a scalar 0 or 1');
  endif
  options.zero_crossings = logical (options.zero_crossings);
  % Omit the opt-in flag by default to preserve saved solver settings
  % and the runtime fingerprint of existing models.
  value = options.fixed_step_codegen;
  if (! (islogical (value) || isnumeric (value)) || ! isreal (value) ...
      || ! isscalar (value) || ! any (value == [0 1]))
    error ('octave_blocks:InvalidOption', 'ob_solver_options: fixed_step_codegen must be a scalar 0 or 1');
  endif
  if (value)
    options.fixed_step_codegen = true;
  else
    options = rmfield (options, 'fixed_step_codegen');
  endif
  value = options.accelerate;
  if (ischar (value) && strcmp (value, 'auto'))
    options.accelerate = 'auto';
  elseif (ischar (value) && strcmp (value, 'octave'))
    options.accelerate = 'octave';
  elseif (ischar (value) && strcmp (value, 'engine'))
    options.accelerate = 'engine';
  elseif ((islogical (value) || isnumeric (value)) && isreal (value) && isscalar (value) ...
          && any (value == [0 1]))
    options.accelerate = logical (value);
  else
    error ('octave_blocks:InvalidOption', ...
           "ob_solver_options: accelerate must be false, true, 'auto', 'octave', or 'engine'");
  endif
  value = options.translate_functions;
  if ((! islogical (value) && ! isnumeric (value)) || ! isreal (value) || ! isscalar (value) ...
      || ! any (value == [0 1]))
    error ('octave_blocks:InvalidOption', 'ob_solver_options: translate_functions must be a scalar 0 or 1');
  endif
  % The default leaves the normalized struct (result.solver_options, saved
  % files) exactly as in 1.1: the field is kept only when it is true.
  if (value)
    options.translate_functions = true;
  else
    options = rmfield (options, 'translate_functions');
  endif
  log_mode = options.log_signals;
  if (! ischar (log_mode) || rows (log_mode) != 1 ...
      || ! any (strcmp (log_mode, {'all', 'scopes', 'compact-scopes'})))
    error ('octave_blocks:InvalidOption', "ob_solver_options: log_signals must be 'all', 'scopes' or 'compact-scopes'");
  endif
  if (strcmp (log_mode, 'all'))
    options = rmfield (options, 'log_signals');
  endif
endfunction
