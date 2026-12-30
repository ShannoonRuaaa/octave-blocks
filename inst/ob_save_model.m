function ob_save_model (file, model, config, options = struct ())
  ## -*- texinfo -*-
  ## @deftypefn {} {} ob_save_model (@var{file}, @var{model}, @var{config}, @var{options})
  ## Save a model struct, configuration and solver options in a MAT file.
  ## @var{config} is @code{[start stop step]}.  The optional @var{options}
  ## struct uses the same solver settings as @code{ob_run}.  Validate all
  ## inputs and write a temporary file beside the destination before
  ## replacing it.  New files include @code{format_version = 1}.  This
  ## function has no return value.  Replacement uses @code{movefile}; this
  ## does not promise crash durability or atomicity on every filesystem.
  ## The opt-in option @code{translate_functions} (1.1.0) is part of the
  ## normalized options, and so written, only when it is true, so files
  ## saved with the default settings hold the same six options as before
  ## and still load in 1.0 and 1.1.
  ##
  ## Inputs:
  ##
  ## @table @var
  ## @item file
  ## Destination path (a nonempty character row); an existing file is
  ## replaced.
  ## @item model
  ## Octave Blocks model struct to validate and save.
  ## @item config
  ## Output grid @code{[start stop step]}.
  ## @item options
  ## Optional solver settings struct, as for @code{ob_run} (default: the
  ## default solver settings).
  ## @end table
  ##
  ## Outputs:
  ##
  ## None; the file holds @code{format_version}, @code{model},
  ## @code{config} and @code{options}.  Read it with @code{ob_load_model}.
  ##
  ## Example:
  ##
  ## @example
  ## file = fullfile (tempdir (), "model.mat");
  ## options = struct ("solver", "ode45", "reltol", 1e-8);
  ## ob_save_model (file, ob_oscillator (), [0 10 0.1], options);
  ## @end example
  ## @seealso{ob_load_model, ob_run}
  ## @end deftypefn

  if (! ischar (file) || rows (file) != 1 || isempty (file))
    error ('ob_save_model:InvalidPath', 'ob_save_model: file path must be a nonempty character row');
  endif
  ob_validate_model (model);
  config = ob_validate_config (config);
  options = ob_solver_options (options);
  if (isfield (model, 'simulink_params') && isstruct (model.simulink_params) ...
      && isscalar (model.simulink_params) && isfield (model.simulink_params, 'NativeSnapshot'))
    model.simulink_params = reconcile_params (model.simulink_params, config, options);
  endif
  % Earlier 1.x releases reject unknown options when loading; the
  % normalized options hold translate_functions only when it is true.
  format_version = 1;
  % Write beside the destination, then replace it only after a successful save.
  folder = fileparts (file);
  if (isempty (folder)), folder = pwd (); endif
  temporary = [tempname(folder) ".mat"];
  unwind_protect
    save ("-mat7-binary", temporary, "format_version", "model", "config", "options");
    [ok, message] = movefile (temporary, file, "f");
    if (! ok), error ('ob_save_model:WriteFailed', 'ob_save_model: %s', message); endif
  unwind_protect_cleanup
    if (exist (temporary, "file")), unlink (temporary); endif
  end_unwind_protect
endfunction

function params = reconcile_params (params, config, options)
  % load_system takes missing fields from the native settings. Discard
  % only overrides superseded by native edits, without evaluating text.
  original = params.NativeSnapshot;
  params = rmfield (params, 'NativeSnapshot');
  grid = {'StartTime', 'StopTime', 'FixedStep'};
  changed = grid(config != original.config);
  keys = {'solver', 'reltol', 'abstol', 'maxstep', 'zero_crossings', 'accelerate'};
  names = {'Solver', 'RelTol', 'AbsTol', 'MaxStep', 'ZeroCrossControl', 'SimulationMode'};
  for k = 1:numel (keys)
    key = keys{k};
    if (! isequal (options.(key), original.options.(key)))
      changed{end+1} = names{k};
    endif
  endfor
  for k = 1:numel (changed)
    if (isfield (params, changed{k})), params = rmfield (params, changed{k}); endif
  endfor
endfunction
