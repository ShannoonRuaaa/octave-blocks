function sd = suppressDiagnostic (source, msg_id, rationale = '')
  % SUPPRESSDIAGNOSTIC  Suppress a diagnostic ID on a model or block.
  key = '__octave_blocks_suppressed_diags__';
  if (isappdata (0, key)), list = getappdata (0, key);
  else list = struct ('Source', {}, 'MessageID', {}, 'Rationale', {}, 'Author', {}, 'Timestamp', {}); endif
  sd = Simulink.SuppressedDiagnostic (source, msg_id, rationale);
  list(end+1) = sd;
  setappdata (0, key, list);
endfunction
