function [value, message] = ob_accelerate_call (name, varargin)
  % Evaluate one Function block for an accelerated (MEX) run.
  %
  %   [value, message] = ob_accelerate_call (name, input1, ...)
  %
  % ob_accelerate passes a handle to this function to MEX builds whose
  % model has Function blocks without a C mapping; their ob_external_call
  % hook calls it with mexCallMATLAB.  It calls the function the way
  % ob_runtime_eval does (feval by name, from this private folder, with the
  % block's inputs) and returns the error message instead of throwing, so an
  % error never unwinds through the compiled code while the simulation
  % thread waits.  The gateway checks the value's class and shape.
  %
  %   copy = ob_accelerate_call (true, input)
  %
  % returns a copy of input in storage Octave owns.  mexCallMATLAB lends a
  % non-scalar input's buffer to the function it calls, and the gateway
  % frees it afterwards; the gateway passes such inputs on as this copy, so
  % that a function which keeps its input does not read freed memory.
  % Assigning an element of a shared array makes Octave copy it first.
  message = '';
  if (islogical (name))
    value = varargin{1};
    value(1) = varargin{1}(1);
    return;
  endif
  try
    value = feval (name, varargin{:});
  catch err
    value = [];
    message = err.message;
    if (isempty (message)), message = 'unknown error'; endif
  end_try_catch
endfunction
