function cs = getChecksum (sys)
  % GETCHECKSUM  Return a 4-element uint32 structural checksum of a block diagram.
  %   cs = Simulink.BlockDiagram.getChecksum (SYS)
  %
  % The checksum covers the loaded model SYS as it is now, including unsaved
  % changes and the contents of subsystems: blocks, connections, sample
  % times, solver settings and block values such as initial conditions and
  % transfer function coefficients. Block positions do not affect it.
  %
  % The numeric values of Gain, Constant, Saturation and Dead Zone blocks
  % are tunable. Only their sizes are included, so changing a Gain from 2
  % to 7 keeps the checksum.
  cs = ob_simulink ('getChecksum', sys);
endfunction
