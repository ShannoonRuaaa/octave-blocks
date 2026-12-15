function test_ob_accelerate_translate ()
  test_path_cleanup = ob_test_setup ();
  % The opt-in solver option translate_functions: accelerated runs compile
  % one-assignment scalar user Functions to C instead of calling Octave.
  % Checks the option and its saving, the Mackey-Glass benchmark term
  % (bit-identical to the Octave call), silent fallback for everything
  % outside the subset, cache keys after edits and shadowing in one session,
  % Octave's precedence against Octave itself, and that standalone exports
  % are unaffected.  Uses a temporary cache directory and temporary folders
  % of test Functions, and removes them afterwards.
  root = fileparts (fileparts (mfilename ('fullpath')));
  private_path = ob_test_private_path ();  % ob_function_translate is in inst/private
  addpath (fullfile (root, 'tests', 'benchmarks'));
  cache = tempname ();
  functions = tempname (); mkdir (functions);
  previous = getenv ('OB_ACCELERATOR_CACHE');
  setenv ('OB_ACCELERATOR_CACHE', cache);
  B = @(type, value, name) struct ('type', type, 'value', value, 'name', name, 'x', 0, 'y', 0);
  on = struct ('translate_functions', true);
  cases = 0;
  unwind_protect
    % Fallback bodies (one Function each, below) and precedence bodies.
    fallback_names = {'ob_tr_two', 'ob_tr_persistent', 'ob_tr_matrix', 'ob_tr_unknown', ...
                      'ob_tr_shadowed', 'ob_tr_nargin', 'ob_tr_string', 'ob_tr_arity'};
    write_function (functions, 'ob_tr_two', ['y = 2 * x;' "\n" '  y = y + 1;']);
    write_function (functions, 'ob_tr_persistent', ['persistent count' "\n" '  y = 2 * x;']);
    write_function (functions, 'ob_tr_matrix', 'y = 2 * x;');
    write_function (functions, 'ob_tr_unknown', 'y = erf (x);');
    write_function (functions, 'ob_tr_shadowed', 'y = tanh (x) + 1;');
    write_function (functions, 'ob_tr_nargin', 'y = x * nargin;');
    write_function (functions, 'ob_tr_string', 'y = x + double (''a'');');
    write_function (functions, 'ob_tr_arity', 'y = 2 * x;', 'y', 'x, w');
    exact = {'a - b - c', 'a / b / c', 'a - b + c', 'a / b * c', 'a + b * c', '-a * b', ...
             'a * -b', 'a - -b', '+a - b', '(a + b) ./ c .* a', ...
             'max (a, b) - min (b, c) + sign (c) + floor (a) + round (-a)', ...
             '1e-3 * a + 1.5e+2 / b - .5 + 2.*c', '0.2 * a ./ (1 + a.^10)'};
    powers = {'-2^2', '2^3^2', '2^-1', '-a^2', 'a^b^2', 'a .^ -b', ...
              'atan2 (a, c) + hypot (b, c) - sqrt (abs (c)) * exp (-b)'};
    bodies = [exact powers];
    precedence_names = arrayfun (@(k) sprintf ('ob_tr_precedence_%d', k), 1:numel (bodies), ...
                                 'uniformoutput', false);
    for k = 1:numel (bodies)
      write_function (functions, precedence_names{k}, ['y = ' bodies{k} ';'], 'y', 'a, b, c');
    endfor
    addpath (functions);
    rehash ();

    % (1) The option: default false; 0/1 and logical values; anything else
    % raises octave_blocks:InvalidOption.  Saved files keep the six earlier
    % options unless it is true.
    assert (isequal (ob_solver_options ().translate_functions, false));
    assert (isequal (ob_solver_options (struct ('translate_functions', 1)).translate_functions, true));
    assert (isequal (ob_solver_options (on).translate_functions, true));
    assert (isequal (fieldnames (ob_solver_options ())', {'solver', 'reltol', 'abstol', 'maxstep', ...
                                                          'zero_crossings', 'accelerate', 'translate_functions'}));
    for bad = {'yes', 2, [1 1], NaN, 1i}
      expect_id (@() ob_run (ob_example (), 0:0.5:1, struct ('translate_functions', bad{1})), ...
                 'octave_blocks:InvalidOption');
    endfor
    expect_id (@() ob_accelerate (ob_example (), 0:0.5:1, struct ('translate_functions', 'yes')), ...
               'octave_blocks:InvalidOption');
    saved = [tempname() '.mat'];
    unwind_protect
      ob_save_model (saved, ob_example (), [0 1 0.5]);
      stored = load (saved);
      assert (isequal (fieldnames (stored.options)', {'solver', 'reltol', 'abstol', 'maxstep', ...
                                                      'zero_crossings', 'accelerate'}));
      [~, ~, loaded] = ob_load_model (saved);
      assert (isequal (loaded.translate_functions, false));
      ob_save_model (saved, ob_example (), [0 1 0.5], on);
      stored = load (saved);
      assert (isequal (stored.options.translate_functions, true));
      [~, ~, loaded] = ob_load_model (saved);
      assert (isequal (loaded.translate_functions, true));
    unwind_protect_cleanup
      if (exist (saved, 'file')), delete (saved); endif
    end_unwind_protect
    cases += 1;

    % (2) Mackey-Glass: the benchmark term is compiled to C; off, it is called
    % in Octave.  Exponent 10 gives the same bits as Octave, so both runs
    % agree exactly, and agree with ob_run as test_ob_accelerate requires.
    benchmarks = ob_benchmark_models ();
    for name = {'mackey_rk4', 'mackey_ode45'}
      item = benchmarks(strcmp ({benchmarks.name}, name{1}));
      t = item.t(item.t <= 60);
      [off, off_info] = ob_accelerate (item.model, t, item.options);
      assert (isequal (off_info.external_functions, {'ob_bench_mackey_term'}), name{1});
      assert (isempty (off_info.translated_functions), name{1});
      assert (isequal (off.solver_options.translate_functions, false));
      assert (isempty (strfind (fileread (off_info.source), 'ob_in[')), name{1});
      options = setfield (item.options, 'translate_functions', true);
      [translated, info] = ob_accelerate (item.model, t, options);
      assert (isequal (info.translated_functions, {'ob_bench_mackey_term'}), name{1});
      assert (isempty (info.external_functions), name{1});
      assert (! strcmp (info.mex, off_info.mex), name{1});
      source = fileread (info.source);
      assert (! isempty (strfind (source, ['((0.20000000000000001 * ob_in[0]) / ' ...
                                           '(1.0 + pow(ob_in[0], 10.0)))'])), name{1});
      assert (isempty (strfind (source, 'ob_external_call')), name{1});
      assert (isequal (translated.flat_values, off.flat_values), [name{1} ': translated values differ']);
      assert (translated.integration_steps == off.integration_steps, [name{1} ': integration steps']);
      assert (isequal (translated.solver_options.translate_functions, true));
      interpreted = ob_run (item.model, t, item.options);
      worst = scaled_error (translated.flat_values, interpreted.flat_values);
      assert (worst <= 1e-12, sprintf ('%s: accelerated/interpreted mismatch %.3g', name{1}, worst));
      assert (translated.integration_steps == interpreted.integration_steps, [name{1} ': steps']);
      via_run = ob_run (item.model, t, setfield (options, 'accelerate', true));
      assert (via_run.accelerated && isequal (via_run.solver_options.translate_functions, true));
      assert (isequal (via_run.flat_values, translated.flat_values));
      [~, again] = ob_accelerate (item.model, t, options);
      assert (again.reused_export && again.cache_hit, name{1});
      assert (isequal (again.translated_functions, {'ob_bench_mackey_term'}), name{1});
      printf ('  %-14s translated: %d samples, error %.3g, compile %.2f s\n', name{1}, numel (t), ...
              worst, info.compile_time);
      cases += 1;
    endfor

    % (3) Outside the subset: every Function keeps its Octave call, without
    % an error, and the results equal ob_run's.  One compile covers two
    % statements, persistent, a matrix input, an unknown function, a
    % shadowed builtin, a private function next to the file, nargin, a
    % string literal and fewer block inputs than declared inputs.
    shadow = tempname (); mkdir (shadow);
    beside = tempname (); mkdir (beside); mkdir (fullfile (beside, 'private'));
    write_function (shadow, 'tanh', 'y = 2 * builtin (''tanh'', x);');
    write_function (beside, 'ob_tr_private_cos', 'y = cos (x);');
    write_function (fullfile (beside, 'private'), 'cos', 'y = 3 * x;');
    quiet = warning ('off', 'Octave:shadowed-function');
    addpath (shadow); addpath (beside); rehash ();
    unwind_protect
      names = [fallback_names {'ob_tr_private_cos'}];
      fallback.blocks = [B('Constant', 0.25, 'Scalar') B('Constant', [1 2], 'Row')];
      fallback.edges = zeros (0, 4);
      for k = 1:numel (names)
        fallback.blocks(end+1) = B('Function', [], names{k});
        source = 1 + strcmp (names{k}, 'ob_tr_matrix');
        fallback.edges(end+1, :) = [source 1 numel(fallback.blocks) 1];
        fallback.blocks(end+1) = B('Scope', [], sprintf ('Scope %d', k));
        fallback.edges(end+1, :) = [numel(fallback.blocks)-1 1 numel(fallback.blocks) 1];
      endfor
      [accelerated, info] = ob_accelerate (fallback, 0:0.5:1, on);
      assert (isempty (info.translated_functions), strjoin (info.translated_functions, ', '));
      for k = 1:numel (names)
        assert (any (strcmp (info.external_functions, names{k})), names{k});
      endfor
      reference = ob_run (fallback, 0:0.5:1);
      assert (isequal (accelerated.flat_values, reference.flat_values));
      shadowed_id = find (strcmp ({fallback.blocks.name}, 'ob_tr_shadowed'));
      assert (isequal (accelerated.flat_values{end, shadowed_id}, 2 * builtin ('tanh', 0.25) + 1));
      % The reasons, through the private translator and resolver.
      file = @(name) fullfile (functions, [name '.m']);
      translate = @(name) ob_function_translate (name, file (name), fileread (file (name)));
      expect_reason (translate ('ob_tr_two'), 'statement');
      expect_reason (translate ('ob_tr_persistent'), 'statement');
      expect_reason (translate ('ob_tr_unknown'), 'unsupported function');
      expect_reason (translate ('ob_tr_shadowed'), 'shadowed');
      expect_reason (translate ('ob_tr_nargin'), 'unsupported name');
      expect_reason (translate ('ob_tr_string'), 'string or transpose');
      private_file = fullfile (beside, 'ob_tr_private_cos.m');
      expect_reason (ob_function_translate ('ob_tr_private_cos', private_file, fileread (private_file)), ...
                     'shadowed');
      arity = translate ('ob_tr_arity');
      assert (arity.ok && arity.inputs == 2 && strcmp (arity.expression, '(2.0 * ob_in[0])'));
      matrix = translate ('ob_tr_matrix');
      assert (matrix.ok && strcmp (matrix.expression, '(2.0 * ob_in[0])'));
    unwind_protect_cleanup
      rmpath (shadow); rmpath (beside);
      remove_folder (shadow); remove_folder (beside);
      rehash (); clear tanh cos;
      warning (quiet);
    end_unwind_protect
    unit = @(varargin) translate_text (functions, varargin{:});
    expect_reason (unit ('y = 2 * x'), 'semicolon');
    expect_reason (ob_function_translate ('ob_tr_unit', fullfile (functions, 'ob_tr_unit.m'), ...
                                          sprintf (['function y = ob_tr_unit (x)\n  y = helper (x);\nendfunction\n' ...
                                                    'function z = helper (x)\n  z = x;\nendfunction\n'])), ...
                   'subfunction');
    expect_reason (unit ('y = 2 * x;', 'varargin'), 'inputs');
    expect_reason (unit ('y = 2 * x;', 'x = 1'), 'inputs');
    expect_reason (unit ('y = 2 * x;', '~, x'), 'inputs');
    expect_reason (unit ("y = 2 * ...\n    x;"), 'continuation');
    expect_reason (unit ('y = x + 2^-1^2;'), 'signed exponent');
    expect_reason (unit ('y = x + 1i;'), 'number');
    expect_reason (unit ('y = x + 0x10;'), 'number');
    expect_reason (unit ('y = x + 1d3;'), 'number');
    expect_reason (unit ('y = x(1);'), 'indexing');
    expect_reason (unit ('y = pi * x;'), 'unsupported name');
    expect_reason (unit ('y = x'';'), 'string or transpose');
    expect_reason (unit ('y = x ++ 1;'), 'token');
    expect_reason (unit ('y = x \ 2;'), 'token');
    expect_reason (unit ('y = x == 2;'), 'token');
    expect_reason (unit ('y = [x 1];'), 'token');
    expect_reason (unit ('z = 2 * x;'), 'statement');
    expect_reason (unit ('y = ob_tr_unit (x);'), 'unsupported function');
    expect_reason (unit ('y = atan2 (x);'), 'unsupported function');
    expect_reason (unit ('y = max (x);'), 'unsupported function');
    expect_reason (unit ('y = 2 * x;', ''), 'inputs');
    expect_reason (ob_function_translate ('ob_tr_unit', fullfile (functions, 'ob_tr_other.m'), ...
                                          sprintf ("function y = ob_tr_unit (x)\n  y = x;\n")), ...
                   'not a function file');
    expect_reason (ob_function_translate ('ob_tr_unit', fullfile (functions, 'ob_tr_unit.m'), ...
                                          sprintf ("y = 2;\n")), 'not a function file');
    [unused, reason] = ob_function_source ('sin');
    assert (! isempty (strfind (reason, 'not a user .m file')), reason);
    [unused, reason] = ob_function_source ('ob_tr_no_such_function');
    assert (! isempty (strfind (reason, 'not a user .m file')), reason);
    [unused, reason] = ob_function_source ('ob_compile_model');
    assert (! isempty (strfind (reason, 'private')), reason);
    [unused, reason] = ob_function_source ('ob_run');
    assert (! isempty (strfind (reason, 'inside the package')), reason);
    [mackey_file, reason] = ob_function_source ('ob_bench_mackey_term');
    assert (! isempty (mackey_file) && isempty (reason), reason);
    mackey = ob_function_translate ('ob_bench_mackey_term', mackey_file, fileread (mackey_file));
    assert (mackey.ok && mackey.inputs == 1, mackey.reason);
    assert (strcmp (mackey.expression, '((0.20000000000000001 * ob_in[0]) / (1.0 + pow(ob_in[0], 10.0)))'), ...
            mackey.expression);
    % Exact C text of the precedence rules.
    expected = {'-2^2', '(-pow(2.0, 2.0))'; '2^3^2', 'pow(pow(2.0, 3.0), 2.0)'; ...
                '2^-1', 'pow(2.0, (-1.0))'; 'x - x - 1', '((ob_in[0] - ob_in[0]) - 1.0)'; ...
                'x / 2 / 3', '((ob_in[0] / 2.0) / 3.0)'; '-x * 2', '((-ob_in[0]) * 2.0)'; ...
                '2.^x', 'pow(2.0, ob_in[0])'; '2./x', '(2.0 / ob_in[0])'; '+x', 'ob_in[0]'; ...
                '-x^2', '(-pow(ob_in[0], 2.0))'; 'x .^ -2 * 3', '(pow(ob_in[0], (-2.0)) * 3.0)'; ...
                'max (x, 1)', '(1.0 > ob_in[0] ? 1.0 : ob_in[0])'; '1.5e-3', '0.0015'; ...
                '2; % a comment; with ''quotes''', '2.0'; '(((x)))', 'ob_in[0]'};
    for k = 1:rows (expected)
      text = ['y = ' expected{k, 1}];
      if (isempty (strfind (text, ';'))), text = [text ';']; endif
      translation = unit (text);
      assert (translation.ok, sprintf ('%s: %s', expected{k, 1}, translation.reason));
      assert (strcmp (translation.expression, expected{k, 2}), ...
              sprintf ('%s gave %s', expected{k, 1}, translation.expression));
    endfor
    cases += 3;

    % (4) Edits in one session: the remembered export and the compiled file
    % follow the file's text (even a comment), and shadowing a builtin the
    % body calls brings the Octave call back until the shadow is removed.
    edited = tempname (); mkdir (edited); addpath (edited);
    unwind_protect
      write_function (edited, 'ob_tr_edit', 'y = 2 * u + 1;', 'y', 'u');
      write_function (edited, 'ob_tr_tanh_user', 'y = tanh (u) + 1;', 'y', 'u');
      rehash ();
      model.blocks = [B('Constant', 0.5, 'C') B('Function', [], 'ob_tr_edit') B('Scope', [], 'S')];
      model.edges = [1 1 2 1; 2 1 3 1];
      [first, info] = ob_accelerate (model, [0 1], on);
      assert (isequal (info.translated_functions, {'ob_tr_edit'}) && isequal (first.flat_values{end, 2}, 2));
      pause (1.1);   % a new modification time, so that Octave reloads the file
      write_function (edited, 'ob_tr_edit', 'y = 3 * u + 1;', 'y', 'u');
      rehash (); clear ob_tr_edit;
      [second, second_info] = ob_accelerate (model, [0 1], on);
      assert (! second_info.reused_export && ! strcmp (second_info.mex, info.mex));
      assert (isequal (second_info.translated_functions, {'ob_tr_edit'}));
      assert (isequal (second.flat_values{end, 2}, 2.5));
      assert (isequal (second.flat_values, ob_run (model, [0 1]).flat_values));
      pause (1.1);
      write_function (edited, 'ob_tr_edit', ['% the same body' "\n" '  y = 3 * u + 1;'], 'y', 'u');
      rehash (); clear ob_tr_edit;
      [third, third_info] = ob_accelerate (model, [0 1], on);
      assert (! third_info.reused_export && ! strcmp (third_info.mex, second_info.mex));
      assert (! third_info.cache_hit && isequal (third.flat_values{end, 2}, 2.5));
      pause (1.1);
      write_function (edited, 'ob_tr_edit', 'y = 2 * u + 1;', 'y', 'u');
      rehash (); clear ob_tr_edit;
      [fourth, fourth_info] = ob_accelerate (model, [0 1], on);
      assert (strcmp (fourth_info.mex, info.mex) && isequal (fourth.flat_values{end, 2}, 2));

      model.blocks(2).name = 'ob_tr_tanh_user';
      [plain, info] = ob_accelerate (model, [0 1], on);
      assert (isequal (info.translated_functions, {'ob_tr_tanh_user'}) && isempty (info.external_functions));
      assert (abs (plain.flat_values{end, 2} - (builtin ('tanh', 0.5) + 1)) <= 4 * eps (2));
      shadow = tempname (); mkdir (shadow);
      quiet = warning ('off', 'Octave:shadowed-function');
      unwind_protect
        write_function (shadow, 'tanh', 'y = 2 * builtin (''tanh'', u);', 'y', 'u');
        addpath (shadow); rehash ();
        [user, info] = ob_accelerate (model, [0 1], on);
        assert (! info.reused_export && isempty (info.translated_functions));
        assert (isequal (info.external_functions, {'ob_tr_tanh_user'}));
        assert (isequal (user.flat_values, ob_run (model, [0 1]).flat_values));
        assert (isequal (user.flat_values{end, 2}, 2 * builtin ('tanh', 0.5) + 1));
      unwind_protect_cleanup
        rmpath (shadow); remove_folder (shadow);
        rehash (); clear tanh;
        warning (quiet);
      end_unwind_protect
      [back, info] = ob_accelerate (model, [0 1], on);
      assert (isequal (info.translated_functions, {'ob_tr_tanh_user'}) && isempty (info.external_functions));
      assert (isequal (back.flat_values, plain.flat_values));
    unwind_protect_cleanup
      rmpath (edited); remove_folder (edited);
      rehash (); clear ob_tr_edit ob_tr_tanh_user;
    end_unwind_protect
    cases += 2;

    % (5) Precedence and associativity against Octave's own evaluation of the
    % same bodies with scalar inputs: exactly equal for + - * / ordering,
    % min/max/sign/floor/round and the exponent-10 power; within 4 eps for
    % the C library's pow and math functions.  One compile.
    values = [1.7 0.3 -2.9];
    precedence.blocks = [B('Constant', values(1), 'a') B('Constant', values(2), 'b') ...
                         B('Constant', values(3), 'c')];
    precedence.edges = zeros (0, 4);
    ids = zeros (1, numel (bodies));
    for k = 1:numel (bodies)
      precedence.blocks(end+1) = B('Function', [], precedence_names{k});
      ids(k) = numel (precedence.blocks);
      precedence.edges(end+1:end+3, :) = [1 1 ids(k) 1; 2 1 ids(k) 2; 3 1 ids(k) 3];
      precedence.blocks(end+1) = B('Scope', [], sprintf ('Scope %d', k));
      precedence.edges(end+1, :) = [ids(k) 1 numel(precedence.blocks) 1];
    endfor
    [result, info] = ob_accelerate (precedence, [0 1], on);
    assert (isequal (info.translated_functions, precedence_names), strjoin (info.external_functions, ', '));
    assert (isempty (info.external_functions));
    for k = 1:numel (bodies)
      expected_value = feval (precedence_names{k}, values(1), values(2), values(3));
      actual = result.flat_values{end, ids(k)};
      if (k <= numel (exact))
        assert (isequal (actual, expected_value), sprintf ('%s: %.17g, Octave %.17g', bodies{k}, actual, expected_value));
      else
        assert (abs (actual - expected_value) <= 4 * eps (abs (expected_value)), ...
                sprintf ('%s: %.17g, Octave %.17g', bodies{k}, actual, expected_value));
      endif
    endfor
    cases += 1;

    % (6) Standalone exports have no host: the option changes nothing and a
    % user Function stays unsupported.
    user_model.blocks = [B('Constant', 0.5, 'C') B('Function', [], 'ob_bench_mackey_term') B('Scope', [], 'S')];
    user_model.edges = [1 1 2 1; 2 1 3 1];
    exported = [tempname() '.c'];
    unwind_protect
      expect_id (@() ob_codegen (user_model, exported, [0 1 0.5], on), 'ob_codegen:Unsupported');
    unwind_protect_cleanup
      if (exist (exported, 'file')), delete (exported); endif
    end_unwind_protect
    cases += 1;
    printf ('Accelerator translation: %d cases passed\n', cases);
  unwind_protect_cleanup
    setenv ('OB_ACCELERATOR_CACHE', previous);
    if (any (strcmp (strsplit (path (), pathsep ()), cache))), rmpath (cache); endif
    if (exist (cache, 'dir'))
      % Loaded MEX files cannot be deleted on Windows; clear them first.
      clear -f ob_accel_*;
      remove_folder (cache);
    endif
    if (any (strcmp (strsplit (path (), pathsep ()), functions))), rmpath (functions); endif
    remove_folder (functions);
  end_unwind_protect
endfunction

function write_function (folder, name, body, outputs = 'y', inputs = 'x')
  fid = fopen (fullfile (folder, [name '.m']), 'w');
  fprintf (fid, "function %s = %s (%s)\n  %s\nendfunction\n", outputs, name, inputs, body);
  fclose (fid);
endfunction

function translation = translate_text (folder, body, inputs = 'x')
  % ob_function_translate on the text of a one-body function ob_tr_unit.
  text = sprintf ("function y = ob_tr_unit (%s)\n  %s\nendfunction\n", inputs, body);
  translation = ob_function_translate ('ob_tr_unit', fullfile (folder, 'ob_tr_unit.m'), text);
endfunction

function remove_folder (folder)
  if (! exist (folder, 'dir')), return; endif
  confirm = confirm_recursive_rmdir (false);
  [ok] = rmdir (folder, 's');
  confirm_recursive_rmdir (confirm);
endfunction

function worst = scaled_error (actual, expected)
  worst = 0;
  for k = 1:numel (expected)
    a = actual{k}; e = expected{k};
    if (isempty (e) && isempty (a)), continue; endif
    assert (isa (a, 'double') && isequal (size (a), size (e)), 'value shape');
    e = double (e);
    worst = max ([worst; abs(a(:) - e(:)) ./ max(1, abs(e(:)))]);
  endfor
endfunction

function expect_id (callback, identifier)
  try
    callback ();
  catch err
    assert (strcmp (err.identifier, identifier), ...
            sprintf ('expected %s, got %s: %s', identifier, err.identifier, err.message));
    return;
  end_try_catch
  error ('test_ob_accelerate_translate: expected an error with identifier %s', identifier);
endfunction

function expect_reason (translation, fragment)
  assert (! translation.ok && ! isempty (strfind (translation.reason, fragment)), ...
          sprintf ('expected a refusal with ''%s'', got ok = %d, reason ''%s''', fragment, ...
                   translation.ok, translation.reason));
endfunction
