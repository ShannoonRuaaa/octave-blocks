function digest = ob_binary_digest (data)
  % With an output argument, save to '-' returns the complete binary
  % stream in memory. Keep the variable name (part of the binary header)
  % and the format identical to the file-based cache keys.
  bytes = save ('-binary', '-', 'data');
  digest = hash ('sha1', bytes);
endfunction
