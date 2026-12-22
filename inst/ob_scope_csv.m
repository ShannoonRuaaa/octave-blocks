function count = ob_scope_csv (result, id, file, stride = 1, port = 1)
  % Write one logged signal to a new CSV file with time in column one.
  %
  %   count = ob_scope_csv (result, id, file, stride, port)
  %
  % Inputs:
  %   result  Completed ob_run result.
  %   id      Block index or hierarchy path as in ob_scope_data.
  %   file    New .csv path on a filesystem supporting hard links.
  %   stride  Keep sample 1 and every stride-th sample after it (default 1).
  %   port    Output port number (default 1).
  %
  % Outputs:
  %   count   Data rows written. No header. Signal columns use Octave
  %           column order. Sampling here does not change solver steps.
  %
  % Example:
  %   r = ob_run (ob_oscillator (), 0:0.01:20);
  %   n = ob_scope_csv (r, 4, 'position.csv', 10);
  if (! isnumeric (stride) || ! isscalar (stride) || ! isreal (stride) ...
      || ! isfinite (stride) || stride < 1 || stride != fix (stride))
    error ('ob_scope_csv:InvalidStride', 'ob_scope_csv: stride must be a positive integer');
  endif
  if (! ischar (file) || rows (file) != 1 || any (file == 0))
    error ('ob_scope_csv:InvalidOutput', 'ob_scope_csv: expected a .csv file name');
  endif
  [folder, base, ext] = fileparts (file);
  if (isempty (folder)), folder = pwd (); endif
  if (isempty (base) || ! strcmpi (ext, '.csv') || ! isfolder (folder))
    error ('ob_scope_csv:InvalidOutput', 'ob_scope_csv: expected a .csv path in an existing folder');
  endif
  [unused, status] = lstat (file);
  if (status == 0)
    error ('ob_scope_csv:InvalidOutput', 'ob_scope_csv: destination already exists');
  endif
  samples = ob_signal_values (result, id, port);
  if (isempty (samples) || numel (samples) != numel (result.t))
    error ('ob_scope_csv:InvalidSignal', 'ob_scope_csv: expected one sample per time');
  endif
  stride = double (stride);
  count = 1 + floor ((numel (samples) - 1) / stride);
  shape = size (samples{1});
  [fid, tmp, message] = mkstemp (fullfile (folder, '.ob-csv-XXXXXX'));
  if (fid < 0), error ('ob_scope_csv:WriteFailed', 'ob_scope_csv: %s', message); endif
  unwind_protect
    for first = 1:4096:count
      indices = 1 + ((first:min (count, first + 4095)) - 1) * stride;
      batch.values = samples(indices(:));
      if (! isequal (size (batch.values{1}), shape))
        error ('ob_scope_csv:InvalidSignal', 'ob_scope_csv: signal size changed');
      endif
      data = ob_scope_data (batch, 1);
      fmt = ['%.17g' repmat(',%.17g', 1, columns (data)) char(10)];
      fprintf (fid, fmt, [result.t(indices(:))(:), data].');
      [message, failed] = ferror (fid);
      if (failed), error ('ob_scope_csv:WriteFailed', 'ob_scope_csv: %s', message); endif
    endfor
    status = fclose (fid);
    fid = -1;
    if (status != 0), error ('ob_scope_csv:WriteFailed', 'ob_scope_csv: close failed'); endif
    % Publish only a complete file. link also refuses a destination
    % created by another process since the initial check.
    [status, message] = link (tmp, file);
    if (status != 0), error ('ob_scope_csv:WriteFailed', 'ob_scope_csv: %s', message); endif
  unwind_protect_cleanup
    if (fid >= 0), fclose (fid); endif
    unlink (tmp);
  end_unwind_protect
endfunction
