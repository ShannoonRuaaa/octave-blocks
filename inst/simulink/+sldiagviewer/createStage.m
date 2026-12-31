function stage = createStage (stage_name, varargin)
  % CREATESTAGE  Create a diagnostic viewer stage and return a cleanup handle.
  model_name = '';
  for k = 1:2:numel (varargin)
    if (k + 1 <= numel (varargin) && strcmpi (varargin{k}, 'ModelName'))
      model_name = varargin{k+1};
    endif
  endfor
  prev = sldiagviewer.diag_log ('get');
  sldiagviewer.diag_log ('push_stage', stage_name, model_name);
  stage = onCleanup (@() sldiagviewer.diag_log ('push_stage', prev.stage, prev.model));
endfunction
