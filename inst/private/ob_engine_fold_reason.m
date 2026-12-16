function text = ob_engine_fold_reason (meta, folds, call, message)
  % Reason R13 of accelerate = 'engine' (doc/CODEGEN.md): a fold row failed.
  %
  %   text = ob_engine_fold_reason (meta, folds, call, message)
  %
  % meta     ob_engine_program's meta (fold_names, fold_locations: the
  %          Function name and block of each fold row)
  % folds    the program's folds table (4 x F {fn, a, b, expected})
  % call     the engine's call output: the one-based fold row whose power
  %          this C library does not return bit for bit (status 11)
  % message  the engine's message output: the library's value, %.17g
  %
  % The reason after "model is outside the accelerate='engine' subset: ".
  % The value is printed again with Octave's %.17g (the C library's printf
  % may write exponents differently); a text that is not a number is kept.
  row = folds(:, call);
  value = str2double (message);
  if (! isnan (value)), message = sprintf ('%.17g', value); endif
  text = sprintf (['Function ''%s'' (block %s) raises %.17g to the power %.17g in its translated C, ' ...
                   'which GCC may evaluate exactly as %.17g in the per-model C, but this C library ' ...
                   'returns %s; the engine could differ from accelerate=true in the last bit ' ...
                   '(constant-libm rule)'], meta.fold_names{call}, meta.fold_locations{call}, ...
                  row(2), row(3), row(4), message);
endfunction
