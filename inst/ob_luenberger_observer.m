function model = ob_luenberger_observer (A, B, C, D, L, x0 = [], rate = [0 0], ports = 'stacked')
  % OB_LUENBERGER_OBSERVER  Estimate states from stacked input [u; y].
  %   model = ob_luenberger_observer (A, B, C, D, L, x0, rate)
  % Continuous: xhat' = A*xhat + B*u + L*(y - C*xhat - D*u).
  % For rate = [period offset] with period > 0 supply discrete matrices
  % and predictor gain L. The same RHS then gives xhat[k+1].
  % Use 'split' as the last argument for separate control and measurement
  % ports when connecting to ob_hybrid_loop. The default is 'stacked'.
  % Example: obs = ob_luenberger_observer (-1, 1, 1, 0, 3);
  n = rows (A); m = columns (B); p = rows (C);
  sizes = {[n n], [n m], [p n], [p m], [n p]};
  params = {A, B, C, D, L};
  for k = 1:5
    validateattributes (params{k}, {'numeric'}, ...
                        {'real','finite','nonsparse','nonempty','size',sizes{k}});
    params{k} = double (params{k});
  endfor
  [A, B, C, D, L] = params{:};
  validateattributes (rate, {'numeric'}, {'real','finite','nonnegative','size',[1 2]});
  F = A - L*C;
  G = [B - L*D, L];
  if (all (rate == 0))
    model = ob_state_space (F, G, eye (n), zeros (n, m+p), x0);
  else
    model = ob_discrete_state_space (F, G, eye (n), zeros (n, m+p), ...
                                     rate(1), x0, rate(2));
  endif
  model.port_shapes = {[m+p 1]};
  if (strcmp (ports, 'split'))
    estimator = model;
    model = ob_builder_block ();
    [model, u] = ob_builder_block (model, 'Inport', 1, 'Command', .08, .25);
    [model, y] = ob_builder_block (model, 'Inport', 2, 'Measurement', .08, .75);
    [model, stacked] = ob_builder_block (model, 'Subsystem', ob_mux ([m p]), ...
                                        'Stack inputs', .36, .5, [u y]);
    [model, state] = ob_builder_block (model, 'Subsystem', estimator, ...
                                      'Observer', .65, .5, stacked);
    model = ob_builder_block (model, 'Outport', 1, 'Estimate', .92, .5, state);
    model.port_shapes = {[m 1], [p 1]};
  elseif (! strcmp (ports, 'stacked'))
    error ('octave_blocks:ObserverPorts', 'Choose stacked or split observer ports');
  endif
endfunction
