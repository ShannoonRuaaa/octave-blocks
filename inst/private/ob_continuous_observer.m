function model = ob_continuous_observer (A, B, C, D, x0, P0, noise)
  if (isfield (noise, 'alternate'))
    % A varying measurement covariance requires a solve at each stage.
    model = ob_recursive_observer (A, B, C, D, x0, [0 0], P0, noise);
    return;
  endif
  % Kalman-Bucy filter. Factor the constant right solves into gains
  % at build time. Both integrators participate in every solver stage.
  n = rows (A); p = rows (C);
  if (isempty (x0)), x0 = zeros (n, 1); endif
  validateattributes (x0, {'numeric'}, {'real','finite','nonsparse','size',[n 1]});
  model = ob_builder_block ();
  u = node ('Inport', 1, 'Command and measurement', .05, .18);
  x = node ('Integrator', double(x0), 'Estimate', .82, .2);
  P = node ('Integrator', P0, 'Error covariance', .82, .8);

  % L = (P*C' + S)/V. Use the same gain for both derivatives.
  factor = node ('Constant', C.'/noise.V, 'Measurement factor', .06, .45);
  varying = node ('Product', [], 'Covariance contribution', .23, .45, [P factor]);
  fixed = node ('Constant', noise.S/noise.V, 'Correlation contribution', .23, .56);
  L = node ('Sum', [], 'Kalman gain', .4, .45, [varying fixed]);

  measured = node ('Gain', [-D eye(p)], 'Measurement minus feedthrough', .2, .23, u);
  predicted = node ('Gain', -C, 'Negative predicted measurement', .2, .34, x);
  residual = node ('Sum', [], 'Innovation', .38, .28, [measured predicted]);
  correction = node ('Product', [], 'State correction', .55, .28, [L residual]);
  drive = node ('Gain', [B zeros(n,p)], 'Input drive', .2, .06, u);
  drift = node ('Gain', A, 'State dynamics', .38, .13, x);
  nominal = node ('Sum', [], 'Nominal derivative', .55, .09, [drift drive]);
  dx = node ('Sum', [], 'Estimate derivative', .69, .2, [nominal correction]);

  % P' = A*P + P*A' + W - L*(C*P + S').
  left = node ('Gain', A, 'Left drift', .06, .76, P);
  at = node ('Constant', A.', 'Transposed dynamics', .06, .93);
  right = node ('Product', [], 'Right drift', .23, .93, [P at]);
  both = node ('Sum', [], 'Covariance drift', .39, .86, [left right]);
  W = node ('Constant', noise.W, 'Process intensity', .39, .97);
  growth = node ('Sum', [], 'Uncorrected covariance derivative', .55, .91, [both W]);
  cp = node ('Gain', -C, 'Negative projected covariance', .06, .63, P);
  cross = node ('Constant', -noise.S.', 'Negative cross intensity', .23, .71);
  projection = node ('Sum', [], 'Negative cross covariance', .39, .65, [cp cross]);
  reduction = node ('Product', [], 'Covariance correction', .55, .65, [L projection]);
  dP = node ('Sum', [], 'Covariance derivative', .69, .8, [growth reduction]);
  model.edges(end+1:end+2,:) = [dx 1 x 1; dP 1 P 1];
  node ('Outport', 1, 'State', .96, .2, x);

  function id = node (kind, value, name, xpos, ypos, sources = [])
    [model, id] = ob_builder_block (model, kind, value, name, xpos, ypos, sources);
  endfunction
endfunction
