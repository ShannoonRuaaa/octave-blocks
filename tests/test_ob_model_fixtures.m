function test_ob_model_fixtures ()
  % Readable models and stable results: every model saved by an earlier
  % release under tests/fixtures/models/<release>/ loads with this release
  % and reproduces the outputs that release computed.
  %
  % Each <name>.mat was written by that release's own ob_save_model (or
  % save_system for command_api_*), and <name>.expected.mat holds the times
  % and Scope traces its ob_run produced (tests/fixtures/models/make_fixtures.m,
  % run with that release's code). Every folder is checked, so a new
  % release's set needs no change here. Tolerances follow the roadmap:
  % 1e-12*max(1,|y|) for rk4 and discrete models (no continuous states), and
  % 10*RelTol*max(1,|y|) for adaptive solvers. ode15s fixtures print a
  % SKIPPED line where Octave lacks SUNDIALS IDA, or fail when OB_REQUIRE_IDA
  % is set. A documented intentional change of results would be listed in
  % INTENTIONAL below with its NEWS entry.
  test_path_cleanup = ob_test_setup ();
  root = fileparts (mfilename ('fullpath'));
  folder = fullfile (root, 'fixtures', 'models');
  intentional = struct ('release', {}, 'name', {}, 'reason', {});   % none so far
  releases = dir (folder);
  releases = releases([releases.isdir] & ! ismember ({releases.name}, {'.', '..'}));
  assert (numel (releases) >= 3, 'test_ob_model_fixtures: fixture releases are missing');
  checked = 0; worst = 0; skipped = 0;
  require_ida = ! any (strcmp (getenv ('OB_REQUIRE_IDA'), {'', '0'}));
  for r = 1:numel (releases)
    files = dir (fullfile (folder, releases(r).name, '*.expected.mat'));
    assert (! isempty (files), 'no fixtures for %s', releases(r).name);
    for f = 1:numel (files)
      name = strrep (files(f).name, '.expected.mat', '');
      label = [releases(r).name '/' name];
      if (any (strcmp ({intentional.release}, releases(r).name) & strcmp ({intentional.name}, name)))
        continue;
      endif
      expected = load (fullfile (folder, releases(r).name, files(f).name)).expected;
      if (strcmp (expected.solver, 'ode15s') && ! ob_ode15s_available ())
        if (require_ida)
          error ('test_ob_model_fixtures:NoIDA', ...
                 '%s: OB_REQUIRE_IDA is set, but this Octave lacks SUNDIALS IDA for ode15s', label);
        endif
        printf ('SKIPPED: %s did not run (this Octave lacks SUNDIALS IDA for ode15s)\n', label);
        skipped += 1;
        continue;
      endif
      [model, config, options] = ob_load_model (fullfile (folder, releases(r).name, [name '.mat']));
      assert (strcmp (options.solver, expected.solver), '%s: solver %s, saved %s', label, options.solver, expected.solver);
      result = ob_run (model, expected.t, options);
      assert (isequal (result.t(:), expected.t(:)), '%s: output times differ', label);
      scopes = ob_scope_paths (model);
      assert (isequal (scopes, expected.scopes), '%s: Scope paths differ', label);
      if (strcmp (expected.solver, 'rk4') || ! ob_has_continuous (model))
        scale = 1e-12;
      else
        scale = 10 * expected.reltol;
      endif
      for s = 1:numel (scopes)
        actual = ob_scope_data (result, scopes{s});
        reference = expected.traces{s};
        assert (isequal (size (actual), size (reference)), '%s: Scope %d shape differs', label, s);
        assert (all (isfinite ([actual(:); reference(:)])), 'Nonfinite fixture trace');
        error_value = max (abs (actual(:) - reference(:)) ./ max (1, abs (reference(:))));
        assert (error_value <= scale, '%s: Scope %d differs by %.3g (tolerance %.3g)', ...
                label, s, error_value, scale);
        worst = max (worst, error_value / scale);
      endfor
      checked += 1;
    endfor
  endfor

  % A command-API model saved by save_system also loads with load_system and
  % keeps its run settings.
  here = fileparts (root);
  addpath (fullfile (here, 'inst', 'simulink'));
  ob_simulink ('bdclose', 'all');
  unwind_protect
    load_system (fullfile (folder, '0.3.0', 'command_api_lag.mat'));
    assert (strcmp (get_param ('command_api_lag', 'Solver'), 'ode45'));
  unwind_protect_cleanup
    ob_simulink ('bdclose', 'all');
  end_unwind_protect
  printf ('Model fixtures: %d models from %d releases reproduce their outputs (worst %.2g of tolerance)\n', ...
          checked, numel (releases), worst);
  if (skipped)
    printf ('SKIPPED: %d ode15s fixture(s) did not run\n', skipped);
  endif
endfunction
