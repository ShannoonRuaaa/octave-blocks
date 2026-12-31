function bp = BlockParameter (block_path = '', name = '', value = '')
  % BLOCKPARAMETER  Create a Simulink.Simulation.BlockParameter struct.
  bp = struct ('BlockPath', block_path, 'Name', name, 'Value', value);
endfunction
