function varargout = ob_quick_check (varargin)
  ## -*- texinfo -*-
  ## @deftypefn  {} {} ob_quick_check ()
  ## @deftypefnx {} {} ob_quick_check (@var{stage}, @dots{})
  ## @deftypefnx {} {@var{report} =} ob_quick_check (@dots{})
  ## Run Octave Blocks test suites from a source checkout on any platform.
  ##
  ## Run it after @code{ob_setup ("tests")}, in @command{octave-cli} or the
  ## Octave GUI; PowerShell is not needed.  Without arguments, run the
  ## @qcode{"quick"} set: headless suites that need no C compiler, no
  ## SUNDIALS IDA and no Qt window.  CI runs the same set on every pull
  ## request.
  ##
  ## Each @var{stage} is @qcode{"quick"}, an Octave stage of
  ## @file{tests/Run-Tests.ps1} such as @qcode{"engine"} or @qcode{"api"}
  ## (read from that file, so the suites match the gates), or @qcode{"all"}
  ## for the quick set and every Octave stage.  @code{ob_quick_check
  ## ("list")} prints the stages and their suites.  The C99 export stages,
  ## the package check, the launcher check and the Qt editor stage are not
  ## Octave stages: run them with @file{tests/run-tests-linux.sh} or
  ## @file{tests/Run-Tests.ps1}.
  ##
  ## All suites run in this Octave process, one after another, whereas the
  ## gate runners start one process per stage.  A suite that stops at an
  ## @code{ode15s} case because this Octave lacks SUNDIALS IDA, or at an
  ## accelerator case when no C compiler was found, is reported as
  ## @qcode{"incomplete"}: it has not passed.
  ##
  ## Without an output argument, a failed or incomplete suite raises
  ## @code{ob_quick_check:Failed} after the summary, so
  ## @command{octave-cli --eval} exits with a nonzero status.  With one,
  ## @var{report} is returned instead: a struct array with fields
  ## @code{stage}, @code{suite}, @code{status} (@qcode{"passed"},
  ## @qcode{"failed"} or @qcode{"incomplete"}), @code{seconds} and
  ## @code{message}.
  ##
  ## Example:
  ## @example
  ## ob_setup ("tests");
  ## ob_quick_check ();                     # before every pull request
  ## ob_quick_check ("engine", "systems");  # stages for a runtime change
  ## @end example
  ## @end deftypefn

  root = fileparts (fileparts (mfilename ("fullpath")));
  addpath (root);
  ob_setup ("tests");
  [stages, scripts] = read_stages (fullfile (root, "tests", "Run-Tests.ps1"));
  names = {stages.name};

  requested = varargin;
  if (isempty (requested))
    requested = {"quick"};
  endif
  if (! iscellstr (requested))
    error ("ob_quick_check:InvalidStage", ...
           "ob_quick_check: give stage names as strings, for example ob_quick_check (\"engine\")");
  endif
  if (any (strcmp (requested, "list")))
    print_stages (stages, scripts);
    if (nargout > 0)
      varargout{1} = struct ("stage", {}, "suite", {}, "status", {}, ...
                             "seconds", {}, "message", {});
    endif
    return;
  endif
  other = intersect (requested, scripts);
  if (! isempty (other))
    error ("ob_quick_check:NotOctaveStage", ...
           ["ob_quick_check: %s cannot run inside Octave alone; use " ...
            "tests/run-tests-linux.sh or tests/Run-Tests.ps1"], strjoin (other(:).', ", "));
  endif
  unknown = setdiff (requested, [{"quick", "all"}, names]);
  if (! isempty (unknown))
    error ("ob_quick_check:UnknownStage", ...
           "ob_quick_check: unknown stage %s; ob_quick_check (\"list\") shows the stages", ...
           strjoin (unknown(:).', ", "));
  endif
  if (any (strcmp (requested, "all")))
    requested = [{"quick"}, names];
  endif

  ## One entry per suite call, in request order, without repeats.
  plan = struct ("stage", {}, "call", {});
  for k = 1:numel (requested)
    if (strcmp (requested{k}, "quick"))
      calls = strcat (quick_suites (), "()");
    else
      calls = stage_calls (stages(strcmp (names, requested{k})).code);
    endif
    for j = 1:numel (calls)
      if (! any (strcmp ({plan.call}, calls{j})))
        plan(end+1) = struct ("stage", requested{k}, "call", calls{j});
      endif
    endfor
  endfor

  [has_compiler, compiler] = compiler_available ();
  has_sundials = sundials_available ();
  printf ("ob_quick_check: GNU Octave %s on %s, %d suite(s)\n", ...
          OCTAVE_VERSION, computer (), numel (plan));
  if (has_compiler)
    printf ("  C compiler:   %s\n", compiler);
  else
    printf ("  C compiler:   not found (mkoctfile -p CC); compiled cases cannot run\n");
  endif
  if (has_sundials)
    printf ("  SUNDIALS IDA: available for ode15s\n");
  else
    printf ("  SUNDIALS IDA: missing from this Octave; ode15s cases cannot run\n");
  endif
  if (! isempty (getenv ("OB_SKIP_ACCELERATOR")))
    printf ("  OB_SKIP_ACCELERATOR is set: some suites skip their accelerated cases\n");
  endif
  fflush (stdout);

  report = struct ("stage", {plan.stage}, "suite", "", "status", "", ...
                   "seconds", 0, "message", "");
  here = pwd ();
  total = tic ();
  for k = 1:numel (plan)
    call = plan(k).call;
    report(k).suite = regexp (call, '^\w+', "match", "once");
    printf ("\n== %s (%s)\n", call, plan(k).stage);
    fflush (stdout);
    start = tic ();
    try
      run_call (call);
      report(k).status = "passed";
    catch err
      [status, message] = classify (err, has_compiler);
      report(k).status = status;
      report(k).message = message;
    end_try_catch
    report(k).seconds = toc (start);
    cd (here);
    printf ("-- %s: %s (%.1f s)\n", report(k).suite, report(k).status, report(k).seconds);
    fflush (stdout);
  endfor

  status = {report.status};
  failed = find (strcmp (status, "failed"));
  incomplete = find (strcmp (status, "incomplete"));
  printf ("\nob_quick_check: %d passed, %d failed, %d incomplete in %.0f s\n", ...
          sum (strcmp (status, "passed")), numel (failed), numel (incomplete), toc (total));
  for k = [incomplete(:).', failed(:).']
    printf ("  %-10s %-34s %s\n", report(k).status, report(k).suite, ...
            regexprep (report(k).message, '\n.*', "", "once"));
  endfor
  if (! isempty (failed) || ! isempty (incomplete))
    if (! has_sundials)
      printf ("This Octave lacks SUNDIALS IDA, so ode15s cases cannot run here (tests/README.md).\n");
    endif
    if (! has_compiler)
      printf ("No working C compiler was found, so compiled and accelerated cases cannot run here.\n");
    endif
  endif
  if (! isempty (incomplete))
    printf ("Incomplete suites have not passed: list them in the pull request.\n");
  endif
  printf ("Not Octave stages, not run here: %s\n", strjoin (scripts(:).', ", "));

  if (nargout > 0)
    varargout{1} = report;
  elseif (! isempty (failed) || ! isempty (incomplete))
    failed = [failed(:); incomplete(:)];
    error ("ob_quick_check:Failed", "ob_quick_check: %d suite(s) failed or incomplete: %s", ...
           numel (failed), strjoin ({report(failed).suite}, ", "));
  endif
endfunction

function names = quick_suites ()
  ## Headless suites that need no ode15s, compile no C, use no accelerator
  ## and open no figure, so they pass on any Octave that meets DESCRIPTION's
  ## Depends line (test_ob_model_fixtures prints a SKIPPED line for its
  ## ode15s fixture without SUNDIALS IDA).  CI runs this set.
  names = {"test_ob_docs", "test_ob_package_layout", "test_ob_help_text", ...
           "test_ob_api_contract", "test_ob_model_format", "test_ob_model_fixtures", ...
           "test_ob_error_identifiers", "test_ob_run", "test_ob_runtime_metadata", ...
           "test_ob_editor_core", "test_ob_user_guide", "test_ob_library_insert", ...
           "test_ob_execution_order_bist", "test_ob_edges_bist", ...
           "test_ob_zc_snapshot_bist", "test_ob_block_parameters_bist", ...
           "test_ob_transport_delay_bist", "test_ob_ode_settings_bist", ...
           "test_ob_dormand_prince_bist"};
endfunction

function [stages, scripts] = read_stages (file)
  ## The Octave stages of tests/Run-Tests.ps1, read the way
  ## tests/run-tests-linux.sh reads them, and the names of the script stages.
  text = fileread (file);
  found = regexp (text, '@\{Name=''([^'']+)''; Code=''([^'']*)''\}', "tokens");
  if (isempty (found))
    error ("ob_quick_check:NoStages", "ob_quick_check: no Octave stages found in %s", file);
  endif
  stages = struct ("name", cellfun (@(t) t{1}, found, "uniformoutput", false), ...
                   "code", cellfun (@(t) t{2}, found, "uniformoutput", false));
  found = regexp (text, '@\{Name=''([^'']+)''; Script=''[^'']*''\}', "tokens");
  scripts = cellfun (@(t) t{1}, found, "uniformoutput", false);
endfunction

function calls = stage_calls (code)
  calls = regexprep (strsplit (code, ";"), '\s+', "");
  calls = calls(! cellfun ("isempty", calls));
endfunction

function run_call (call)
  ## Evaluate one suite call in its own workspace.
  eval ([call ";"]);
endfunction

function [status, message] = classify (err, has_compiler)
  ## A suite that stops because this Octave or machine lacks a prerequisite
  ## is incomplete; any other error is a failure.
  status = "failed";
  message = err.message;
  if (any (strcmp (err.identifier, {"ob_run:ode15sUnavailable", ...
                                    "test_ob_model_fixtures:NoIDA", ...
                                    "test_ob_ode45_agreement:NoIDA"})))
    status = "incomplete";
    message = "stopped at an ode15s case: this Octave lacks SUNDIALS IDA";
  elseif (! has_compiler && strcmp (err.identifier, "octave_blocks:accelerate_unavailable"))
    status = "incomplete";
    message = "stopped at an accelerator case: no working C compiler was found";
  endif
endfunction

function yes = sundials_available ()
  ## The test in inst/private/ob_ode15s_available.m.
  yes = true;
  try
    features = __octave_config_info__ ("build_features");
    yes = logical (features.SUNDIALS_IDA && features.SUNDIALS_NVECSERIAL);
  catch
    ## Unknown configuration layout: let the suites report for themselves.
  end_try_catch
endfunction

function [ok, name] = compiler_available ()
  ## The C compiler that mkoctfile uses, if it runs.
  ok = false;
  name = "";
  try
    [name, status] = mkoctfile ("-p", "CC");
  catch
    name = "";
    return;
  end_try_catch
  name = strtrim (name);
  if (status != 0 || isempty (name))
    return;
  endif
  [status, ~] = system (sprintf ("%s --version", name));
  if (status != 0)
    [status, ~] = system (sprintf ("\"%s\" --version", name));   # a path with spaces
  endif
  ok = (status == 0);
endfunction

function print_stages (stages, scripts)
  printf ("quick: %s\n", strjoin (quick_suites (), " "));
  for k = 1:numel (stages)
    printf ("%s: %s\n", stages(k).name, strjoin (stage_calls (stages(k).code), " "));
  endfor
  printf ("all: quick and every stage above\n");
  printf ("Not Octave stages (tests/run-tests-linux.sh or tests/Run-Tests.ps1): %s\n", ...
          strjoin (scripts(:).', ", "));
endfunction
