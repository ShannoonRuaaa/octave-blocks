function cs = getChecksum (sys)
  % GETCHECKSUM  Return a 4-element uint32 structural checksum of a block diagram.
  cs = ob_simulink ('getChecksum', sys);
endfunction
