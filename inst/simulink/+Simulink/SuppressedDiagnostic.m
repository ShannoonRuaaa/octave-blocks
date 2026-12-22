function sd = SuppressedDiagnostic (source = '', msg_id = '', rationale = '', author = '')
  % SUPPRESSEDDIAGNOSTIC  Create a Simulink.SuppressedDiagnostic-compatible struct.
  sd = struct ('Source', source, 'MessageID', msg_id, 'Rationale', rationale, ...
               'Author', author, 'Timestamp', datestr (now (), 'yyyy-mm-dd HH:MM:SS'));
endfunction
