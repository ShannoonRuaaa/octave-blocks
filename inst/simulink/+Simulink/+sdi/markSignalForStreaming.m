function markSignalForStreaming (block_path, port_idx = 1, state = 'on')
  % MARKSIGNALFORSTREAMING  Record streaming flag for a block output port.
  root = ob_simulink ('bdroot', block_path);
  key = sprintf ('Stream_%s_p%d', regexprep (block_path, '[^A-Za-z0-9_]', '_'), port_idx);
  ob_simulink ('add_param', root, key, state);
endfunction
