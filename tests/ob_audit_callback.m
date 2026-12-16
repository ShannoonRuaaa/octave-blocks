function y = ob_audit_callback (u, model = [], mode = [])
  % Exercise nested calls to the same MEX and an exception that disappears
  % on retry. Only trigger after t=0, outside initialization/shape probes.
  persistent inner backend busy failures
  if (nargin > 1)
    inner = model; backend = mode; failures = 0; busy = false; y = 0;
  elseif (nargin == 0)
    y = failures;
  else
    y = u;
    if (busy || u == 0), return; endif
    if (u == .5)
      busy = true;
      unwind_protect
        nested = ob_run (inner, [0 .5], struct ('accelerate', backend));
        y += ob_scope_data (nested, 3)(end);
      unwind_protect_cleanup
        busy = false;
      end_unwind_protect
    elseif (u == 1)
      failures += 1;
      if (failures == 1), error ('ob_audit:Once', 'first invocation failed'); endif
    endif
  endif
endfunction
