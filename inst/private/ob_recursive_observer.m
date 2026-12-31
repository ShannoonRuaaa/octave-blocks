function model = ob_recursive_observer (A, B, C, D, x0, rate, P0, noise)
  % Joint linear prediction for [next state; current state; measurement].
  % Condition on one sensor at a time using Schur complements. Keeping
  % all cross terms supports correlated sensors without an inverse block.
  n = rows (A); m = columns (B); p = rows (C);
  if (isempty (x0)), x0 = zeros (n, 1); endif
  validateattributes (x0, {'numeric'}, {'real','finite','nonsparse','size',[n 1]});
  x0 = double (x0);
  tracked = isfield (noise, 'tracking');
  if (tracked)
    model = noise.tracking.model;
    u = noise.tracking.input;
    B = zeros (n, m);
  else
    model = ob_builder_block ();
    u = node ('Inport', 1, 'Command and measurement');
  endif
  continuous = rate(1) == 0;
  if (continuous)
    memory = 'Integrator';
    covariance_name = 'Error covariance';
  else
    memory = 'Unit Delay';
    covariance_name = 'Prior covariance';
  endif
  state = node (memory, x0, 'Prediction memory');
  prior = state;
  clocks = state;
  if (tracked)
    held = noise.tracking.held;
    prior = node ('Sum', [], 'Prior estimate', [state held]);
    clocks(end+1) = held;
  endif
  cov = node (memory, P0, covariance_name);
  clocks(end+1) = cov;
  % Sampled predictors also carry the prior for a possible current output.
  extra = n * ! continuous;
  T = [A; eye(extra,n); C];
  U = [B zeros(n,p); zeros(extra,m+p); D -eye(p)];
  pick = [eye(n) zeros(n,extra+p)];
  predicted = node ('Gain', T, 'State contribution', prior);
  inputs = node ('Gain', U, 'Input and negative measurement', u);
  mu = node ('Sum', [], 'Joint prediction', [predicted inputs]);
  if (tracked)
    % The continuous state already integrates the command. Store only
    % the discrete remainder, as in the fixed-gain tracked predictor.
    adjust = node ('Gain', [noise.tracking.reset-A; zeros(n+p,n)], 'Interval compensation', held);
    mu = node ('Sum', [], 'Adjusted prediction', [mu adjust]);
  endif
  left = node ('Gain', T, 'Propagate covariance', cov);
  right = node ('Constant', T.', 'Transition transpose');
  if (continuous)
    % T*P*pick + pick'*P*T' gives [A*P+P*A', P*C'; C*P, 0].
    % Eliminating the sensor rows yields both Riccati and state derivatives.
    select = node ('Constant', pick, 'State selector');
    first = node ('Product', [], 'Left drift', [left select]);
    padded = node ('Gain', pick.', 'Padded covariance', cov);
    second = node ('Product', [], 'Right drift', [padded right]);
    propagated = node ('Sum', [], 'Covariance drift', [first second]);
  else
    propagated = node ('Product', [], 'Projected covariance', [left right]);
  endif
  added = node ('Constant', joint_noise (noise, extra), 'Joint noise');
  if (isfield (noise, 'alternate'))
    port = node ('Inport', 2, 'Noise blend');
    weight = node ('Saturation', [0 1], 'Alternate weight', port);
    one = node ('Constant', 1, 'Unity');
    neg = node ('Gain', -1, 'Negative weight', weight);
    base = node ('Sum', [], 'Base weight', [one neg]);
    alt = node ('Constant', joint_noise (noise.alternate, extra), 'Alternate noise');
    term1 = node ('Product', [], 'Weighted base', [added base]);
    term2 = node ('Product', [], 'Weighted alternate', [alt weight]);
    added = node ('Sum', [], 'Blended noise', [term1 term2]);
  endif
  joint = node ('Sum', [], 'Joint covariance', [propagated added]);
  for j = 1:p
    select = zeros (1, n+extra+p);
    select(n+extra+j) = 1;
    label = sprintf (' %d', j);
    row = node ('Gain', select, ['Sensor row' label], joint);
    axis = node ('Constant', select.', ['Sensor axis' label]);
    column = node ('Product', [], ['Sensor column' label], [joint axis]);
    variance = node ('Gain', select, ['Innovation variance' label], column);
    inverse = node ('Function', [], 'ob_simulink_reciprocal', variance);
    scaled = node ('Gain', -1, ['Negative precision' label], inverse);
    gain = node ('Product', [], ['Negative gain' label], [column scaled]);
    residual = node ('Gain', select, ['Negative innovation' label], mu);
    change = node ('Product', [], ['State update' label], [gain residual]);
    mu = node ('Sum', [], ['Conditional mean' label], [mu change]);
    delta = node ('Product', [], ['Covariance update' label], [gain row]);
    joint = node ('Sum', [], ['Conditional covariance' label], [joint delta]);
  endfor
  next = node ('Gain', pick, 'Next prediction', mu);
  rows_next = node ('Gain', pick, 'Prediction rows', joint);
  cols_next = node ('Constant', pick.', 'Prediction columns');
  P = node ('Product', [], 'Next covariance', [rows_next cols_next]);
  model.edges(end+1:end+2,:) = [next 1 state 1; P 1 cov 1];
  output = prior;
  if (noise.current)
    estimate = node ('Gain', [zeros(n) eye(n) zeros(n,p)], 'Current estimate', mu);
    output = node ('Rate Transition', x0, 'Sample estimate', estimate);
    clocks(end+1) = output;
  endif
  node ('Outport', 1, 'State', output);
  count = numel (model.blocks);
  model.sample_times = zeros (count, 2);
  model.sample_times(clocks,:) = repmat (rate, numel (clocks), 1);
  for k = 1:count
    model.blocks(k).x = .06 + .88 * mod (k-1, 7) / 6;
    model.blocks(k).y = .06 + .88 * floor ((k-1)/7) / ceil ((count-1)/7);
  endfor

  function id = node (kind, value, name, sources = [])
    [model, id] = ob_builder_block (model, kind, value, name, .5, .5, sources);
  endfunction
endfunction

function value = joint_noise (noise, extra)
  n = rows (noise.W); p = rows (noise.V);
  value = [noise.W zeros(n,extra) noise.S; zeros(extra,n+extra+p); ...
           noise.S.' zeros(p,extra) noise.V];
endfunction
