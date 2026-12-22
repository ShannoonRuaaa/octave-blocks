function result = ob_runtime_probe (input)
  % Callback for verifying disabled execution and failed solver retries.
  persistent calls = 0;
  if (nargin == 0), result = calls; return; endif
  calls += 1;
  error ('ob_runtime_probe:Failure', 'Unexpected function evaluation');
endfunction
