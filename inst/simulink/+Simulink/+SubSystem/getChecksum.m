function cs = getChecksum (subsys)
  % GETCHECKSUM  Return a 4-element uint32 structural checksum of a subsystem.
  cs = ob_simulink ('getSubSystemChecksum', subsys);
endfunction
