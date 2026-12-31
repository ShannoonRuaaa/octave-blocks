function lines = ob_c_fixed_step (solver, mode, entries = [])
  % Emit fixed-step integration body for ode1, ode2, ode3, and ode5.
  %   mode: 'flat' (ob_integrate on flat state[]), 'limited' (flat with
  %         saturated[] and optional initial), 'engine' (runtime buffers),
  %         'shared' (conditional tree
  %         ob_integrate_shared), 'event' (event tree ob_event_flow).
  % Keeps stage order and weights identical to ob_runtime_integrate.m.
  switch (solver)
    case 'ode1'
      stages = {};
      update = 'h*k1[%s]';
      nstages = 1;
    case 'ode2'
      stages = {struct('time', 'end', 'left', 1, 'terms', {{'h', 1}})};
      update = 'h/2.0*(k1[%s]+k2[%s])';
      nstages = 2;
    case 'ode3'
      stages = {struct('time', 'start+h/2.0', 'left', 0, 'terms', {{'h/2.0', 1}}), ...
                struct('time', 'start+3.0*h/4.0', 'left', 0, 'terms', {{'3.0*h/4.0', 2}})};
      update = 'h*(2.0*k1[%s]+3.0*k2[%s]+4.0*k3[%s])/9.0';
      nstages = 3;
    case 'ode5'
      stages = { ...
        struct('time', 'start+h/5.0', 'left', 0, 'terms', {{'h/5.0', 1}}), ...
        struct('time', 'start+3.0*h/10.0', 'left', 0, 'terms', {{'h*(3.0/40.0)', 1, 'h*(9.0/40.0)', 2}}), ...
        struct('time', 'start+4.0*h/5.0', 'left', 0, 'terms', {{'h*(44.0/45.0)', 1, '-h*(56.0/15.0)', 2, 'h*(32.0/9.0)', 3}}), ...
        struct('time', 'start+8.0*h/9.0', 'left', 0, 'terms', {{'h*(19372.0/6561.0)', 1, '-h*(25360.0/2187.0)', 2, 'h*(64448.0/6561.0)', 3, '-h*(212.0/729.0)', 4}}), ...
        struct('time', 'end', 'left', 1, 'terms', {{'h*(9017.0/3168.0)', 1, '-h*(355.0/33.0)', 2, 'h*(46732.0/5247.0)', 3, 'h*(49.0/176.0)', 4, '-h*(5103.0/18656.0)', 5}})};
      update = 'h*(35.0/384.0*k1[%s]+500.0/1113.0*k3[%s]+125.0/192.0*k4[%s]-2187.0/6784.0*k5[%s]+11.0/84.0*k6[%s])';
      nstages = 6;
    otherwise
      error ('ob_codegen:Unsupported', 'ob_codegen: unsupported fixed-step solver ''%s''', solver);
  endswitch
  knames = strjoin (arrayfun (@(s) sprintf ('k%d[%s]', s, storage_name (mode)), 1:nstages, 'uniformoutput', false), ', ');
  lines = {};
  if (strcmp (mode, 'flat'))
    add (['  double ' knames ';']);
    if (nstages > 1), add ('  double stage[OB_STATE_STORAGE];'); endif
    add ('  const double h = end - start;', ...
         '  int status = ob_rhs(model, start, state, k1, 0); if (status != OB_OK) return status;');
    for s = 1:numel (stages)
      st = stages{s};
      expr = stage_expr ('state[i]', st.terms, 'i');
      add (sprintf ('  for (size_t i = 0; i < OB_STATE_COUNT; ++i) stage[i] = %s;', expr));
      add (sprintf ('  status = ob_rhs(model, %s, stage, k%d, %d); if (status != OB_OK) return status;', st.time, s + 1, st.left));
    endfor
    add (sprintf ('  for (size_t i = 0; i < OB_STATE_COUNT; ++i) state[i] += %s;', fmt_update (update, 'i')));
  elseif (any (strcmp (mode, {'limited','engine'})))
    % The engine supplies reusable scratch arrays and a runtime state
    % count. Both paths emit the same stage and update expressions.
    if (strcmp (mode,'engine'))
      count = 'count';
      rhs = 'e_rhs_limited(p, ';
      initial = 'e_derivatives(p, ';
    else
      count = 'OB_STATE_COUNT';
      rhs = 'ob_rhs(model, ';
      initial = 'ob_derivatives(';
      add (['  double ' knames ';']);
      if (nstages > 1), add ('  double stage[OB_STATE_STORAGE];'); endif
    endif
    add (['  if (initial) ' initial 'initial, saturated, k1);'], ...
         ['  else { status = ' rhs 'start, state, k1, 0, saturated); if (status != OB_OK) return status; }']);
    for s = 1:numel (stages)
      st = stages{s};
      expr = stage_expr ('state[i]', st.terms, 'i');
      add (sprintf ('  for (size_t i = 0; i < %s; ++i) stage[i] = %s;', count, expr));
      add (sprintf ('  status = %s%s, stage, k%d, %d, saturated); if (status != OB_OK) return status;', rhs, st.time, s + 1, st.left));
    endfor
    add (sprintf ('  for (size_t i = 0; i < %s; ++i) state[i] += %s;', count, fmt_update (update, 'i')));
  elseif (strcmp (mode, 'shared'))
    add ('static int ob_integrate_shared(ob_model *m,double start,double end){', ...
         ['  ob_model base=*m;double ' knames ';'], ...
         '  const double h=end-start;ob_model stage=base;int status=ob_shared_rhs(&stage,start,k1,0);if(status!=OB_OK)return status;');
    for s = 1:numel (stages)
      st = stages{s};
      add ('  stage=base;');
      offset = 0;
      for e = entries
        idx = sprintf ('%d+i', offset);
        expr = stage_expr (sprintf ('base.%sstate[%d+i]', e.access, e.state), st.terms, idx);
        add (sprintf ('  for(size_t i=0;i<%d;++i)stage.%sstate[%d+i]=%s;', e.size, e.access, e.state, expr));
        offset += e.size;
      endfor
      add (sprintf ('  status=ob_shared_rhs(&stage,%s,k%d,%d);if(status!=OB_OK)return status;', st.time, s + 1, st.left));
    endfor
    offset = 0;
    for e = entries
      idx = sprintf ('%d+i', offset);
      add (sprintf ('  for(size_t i=0;i<%d;++i)m->%sstate[%d+i]+=%s;', e.size, e.access, e.state, fmt_update (update, idx)));
      offset += e.size;
    endfor
    add ('  return ob_eval(m,end,m->state,m->value,1,NULL,NULL,m,0.0,0,NULL);','}');
  else
    % mode == 'event'
    add ('static int ob_event_flow(const ob_model *origin,double begin,double finish,int left,const int *mode,ob_model *result){', ...
         ['  const double h=finish-begin;ob_model stage;double ' knames ';'], ...
         '  if(!isfinite(h)||h<0.0)return OB_BAD_ARGUMENT;', ...
         '  *result=*origin;if(h==0.0)return ob_event_evaluate(result,finish,left,mode);', ...
         '  stage=*origin;int status=ob_event_rhs(&stage,begin,k1,0,mode);if(status!=OB_OK)return status;');
    for s = 1:numel (stages)
      st = stages{s};
      time = st.time;
      time = strrep (strrep (time, 'start', 'begin'), 'end', 'finish');
      endpoint = '0';
      if (st.left), endpoint = 'left'; endif
      add ('  stage=*origin;');
      offset = 0;
      for e = entries
        idx = sprintf ('%d+i', offset);
        expr = stage_expr (sprintf ('origin->%sstate[%d+i]', e.access, e.state), st.terms, idx);
        add (sprintf ('  for(size_t i=0;i<%d;++i)stage.%sstate[%d+i]=%s;', e.size, e.access, e.state, expr));
        offset += e.size;
      endfor
      add (sprintf ('  status=ob_event_rhs(&stage,%s,k%d,%s,mode);if(status!=OB_OK)return status;', time, s + 1, endpoint));
    endfor
    offset = 0;
    for e = entries
      idx = sprintf ('%d+i', offset);
      add (sprintf ('  for(size_t i=0;i<%d;++i){result->%sstate[%d+i]=origin->%sstate[%d+i]+%s;', ...
                    e.size, e.access, e.state, e.access, e.state, fmt_update (update, idx)), ...
           sprintf ('    if(!isfinite(result->%sstate[%d+i]))return OB_NONFINITE;}', e.access, e.state));
      offset += e.size;
    endfor
  endif

  function add (varargin), lines = [lines varargin]; endfunction
endfunction

function name = storage_name (mode)
  if (strcmp (mode, 'flat') || strcmp (mode, 'limited')), name = 'OB_STATE_STORAGE';
  elseif (strcmp (mode, 'shared')), name = 'OB_CONTINUOUS_COUNT';
  else, name = 'OB_CONTINUOUS_STORAGE'; endif
endfunction

function expr = stage_expr (base, terms, idx)
  expr = base;
  for t = 1:2:numel (terms)
    coeff = terms{t};
    k = terms{t+1};
    if (coeff(1) == '-')
      expr = sprintf ('%s-%s*k%d[%s]', expr, coeff(2:end), k, idx);
    else
      expr = sprintf ('%s+%s*k%d[%s]', expr, coeff, k, idx);
    endif
  endfor
endfunction

function text = fmt_update (template, idx)
  slots = sum (template == '%');
  args = repmat ({idx}, 1, slots);
  text = sprintf (template, args{:});
endfunction
