function test_ob_csv_runner ()
  cleanup = ob_test_setup ();
  scratch = tempname ();
  mkdir (scratch);
  unwind_protect
    matrix = ob_example ();
    matrix.blocks(1).type = 'Constant';
    matrix.blocks(1).value = [1 3; 2 4];
    matrix.blocks(2).type = 'Integrator';
    matrix.blocks(2).value = zeros (2);
    check_runner (scratch, matrix, 3, 'ode45');
    check_runner (scratch, ob_subsystem_example (), 4, 'rk4');
    check_runner (scratch, ob_conditional_example (), 4, 'rk4');
  unwind_protect_cleanup
    rmdir (scratch, 's');
  end_unwind_protect
  disp ('Standalone C CSV selection tests passed');
endfunction

function check_runner (scratch, model, scope, solver)
  gcc = 'gcc';
  if (ispc ()), gcc = fullfile (OCTAVE_HOME (), 'bin', 'gcc.exe'); endif
  options = struct ('solver', solver);
  config = [0 6 0.5];
  r = ob_run (model, 0:0.5:6, options);
  expected = [r.t, ob_scope_data(r, scope)];
  source = fullfile (scratch, 'model.c');
  ob_codegen (model, source, config, options);
  wrapper = fullfile (scratch, 'runner.c');
  binary = fullfile (scratch, 'runner.exe');
  for filtered = [false true]
    f = fopen (wrapper, 'w');
    fprintf (f, '#define OB_STANDALONE\n');
    if (filtered)
      fprintf (f, '#define OB_LOG_STRIDE 5\n#define OB_LOG_BLOCK(b) ((b) + 1 == OB_BLOCK_COUNT)\n');
    endif
    fprintf (f, '#include "model.c"\n');
    fclose (f);
    [status, msg] = system (sprintf ('"%s" -std=c99 -O2 -Wall -Wextra -Werror "%s" -lm -o "%s"', ...
                                    gcc, wrapper, binary));
    assert (status == 0, msg);
    [status, text] = system (['"' binary '"']);
    assert (status == 0, text);
    lines = strsplit (strtrim (text), "\n");
    headers = strsplit (strtrim (lines{1}), ',');
    actual = cell2mat (cellfun (@(s) str2double (strsplit (s, ',')), lines(2:end)', ...
                                'uniformoutput', false));
    assert (numel (headers), columns (actual));
    if (filtered)
      assert (actual, expected(1:5:end, :), 1e-10);
      assert (strcmp (headers{2}, sprintf ('b%d_e1', scope)));
    else
      assert (actual(:, [1, end-columns(expected)+2:end]), expected, 1e-10);
    endif
  endfor
endfunction
