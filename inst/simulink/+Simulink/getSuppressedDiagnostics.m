function list = getSuppressedDiagnostics (model = '')
  % GETSUPPRESSEDDIAGNOSTICS  List suppressed diagnostics, optionally filtered by model prefix.
  key = '__octave_blocks_suppressed_diags__';
  if (! isappdata (0, key))
    list = struct ('Source', {}, 'MessageID', {}, 'Rationale', {}, 'Author', {}, 'Timestamp', {});
    return;
  endif
  list = getappdata (0, key);
  if (! isempty (model) && ! isempty (list))
    keep = false (1, numel (list));
    for k = 1:numel (list)
      keep(k) = strcmp (list(k).Source, model) || strncmp (list(k).Source, [model '/'], numel (model) + 1);
    endfor
    list = list(keep);
  endif
endfunction
