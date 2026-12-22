function restoreDiagnostic (source, msg_id = '')
  % RESTOREDIAGNOSTIC  Restore previously suppressed diagnostic(s) for a source.
  key = '__octave_blocks_suppressed_diags__';
  if (! isappdata (0, key)), return; endif
  list = getappdata (0, key);
  if (isempty (list)), return; endif
  keep = true (1, numel (list));
  for k = 1:numel (list)
    if (strcmp (list(k).Source, source) && (isempty (msg_id) || strcmp (list(k).MessageID, msg_id)))
      keep(k) = false;
    endif
  endfor
  setappdata (0, key, list(keep));
endfunction
