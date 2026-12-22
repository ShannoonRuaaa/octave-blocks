function grp = Sequential (varargin)
  % SEQUENTIAL  Combine design-study elements element-by-element in lockstep.
  grp = struct ('Kind', 'Sequential', 'Elements', {varargin});
endfunction
