function test_ob_scope_csv ()
  test_path_cleanup = ob_test_setup ();
  folder = tempname ();
  mkdir (folder);
  unwind_protect
    file = fullfile (folder, 'position data.csv');
    r = ob_run (ob_oscillator (), 0:0.01:0.1);
    assert (ob_scope_csv (r, 4, file, 3), 4);
    original = fileread (file);
    assert (dlmread (file, ','), [r.t(1:3:end), cos(r.t(1:3:end))], 1e-10);
    fail ('ob_scope_csv (r, 4, file)', 'already exists');
    assert (strcmp (fileread (file), original));
    unlink (file);
    for stride = {0, -1, 1.5, NaN, Inf, 'x', [2 3]}
      fail ('ob_scope_csv (r, 4, file, stride{1})', 'positive integer');
    endfor
    fail ('ob_scope_csv (r, 4, [file ".txt"])', 'expected a .csv');
    % Hierarchical second port, matrix column order and a final short batch.
    r.signal_map = struct ('path', [1 2], 'outputs', [1 2]);
    r.t = (0:4096)';
    r.flat_values = repmat ({0, [1 3; 2 4]}, numel (r.t), 1);
    assert (ob_scope_csv (r, [1 2], file, 1, 2), 4097);
    assert (dlmread (file, ','), [r.t, repmat(1:4, 4097, 1)]);
    unlink (file);
    r.flat_values{end, 2} = 0;
    fail ('ob_scope_csv (r, [1 2], file, 1, 2)', 'signal size changed');
    assert (isempty (setdiff (readdir (folder), {'.', '..'})));
  unwind_protect_cleanup
    rmdir (folder, 's');
  end_unwind_protect
  disp ('Scope CSV tests passed');
endfunction
