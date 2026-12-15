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
  ## The opt-in option @code{translate_functions} (1.2.0) is written only
  ## when it is true, so files saved with the default settings hold the
  ## same six options as before and still load in 1.0 and 1.1;
  ## @code{ob_load_model} fills it in as false.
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
  % Earlier 1.x releases reject unknown options when loading.
  if (! options.translate_functions), options = rmfield (options, 'translate_functions'); endif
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
