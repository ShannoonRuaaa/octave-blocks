function tf = target (t = '')
  % TARGET  Simulink/MATLAB Coder target query shim (interpreted execution returns MATLAB / '').
  if (nargin == 0)
    tf = 'MATLAB';
  else
    tf = strcmpi (t, 'MATLAB') || isempty (t);
  endif
endfunction
