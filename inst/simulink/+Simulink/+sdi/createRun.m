function [run_id, run_index, sig_ids] = createRun (run_name = '', varargin)
  % CREATERUN  Create a new Simulink.sdi run and optionally populate it with signals.
  [run_id, run_index] = Simulink.sdi.sdi_store ('create_run', run_name);
  sig_ids = [];
  if (! isempty (varargin))
    sig_ids = Simulink.sdi.addToRun (run_id, varargin{:});
  endif
endfunction
