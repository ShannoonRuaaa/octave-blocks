function digest = getFileChecksum (filename)
  % GETFILECHECKSUM  Return the MD5 hex checksum of a file on disk.
  if (! ischar (filename) || ! exist (filename, 'file'))
    error ('ob_simulink:NotFound', 'Simulink.getFileChecksum: file ''%s'' not found', filename);
  endif
  digest = hash ('md5', fileread (filename));
endfunction
