function [model, L, P, Mx] = ob_luenberger_observer (A, B, C, D, L, x0 = [], rate = [0 0], ports = 'stacked', prediction = 'standard')
  % OB_LUENBERGER_OBSERVER  Estimate states from stacked input [u; y].
  %   model = ob_luenberger_observer (A, B, C, D, L, x0, rate)
  % Continuous: xhat' = A*xhat + B*u + L*(y - C*xhat - D*u).
  % For rate = [period offset] with period > 0 supply discrete matrices
  % and predictor gain L. The same RHS then gives xhat[k+1].
  % After pkg load control, pass struct ('poles', poles) in place of L
  % to assign the eigenvalues of A-L*C. Use continuous or discrete poles
  % matching A. The optional second output is the numeric gain.
  % For steady-state Kalman design use struct ('Q', Q, 'R', R) instead.
  % Optional fields G, H and N specify process-noise injection, noise
  % feedthrough and cross covariance. P returns the error covariance
  % (prior for sampled predictors), or [] for other gain specifications.
  % Sampled designs use per-step covariances even with 'track-input'.
  % Supply P0 to integrate the continuous covariance or update it at
  % every discrete hit. L, P and Mx then describe the initial design.
  % With P0, set alternate to a second Q,R,N profile for a scalar
  % blend input (last port, saturated to [0,1]). Returned gains use
  % the base profile. Both profiles share the same G and H.
  % Set the noise structure's type field to 'current' for a sampled
  % estimate corrected at the measurement hit. Mx is its innovation
  % gain, or [] for the default 'delayed' predictor and other designs.
  % With prediction = 'track-input', supply continuous A and B, a positive
  % sample period and a discrete predictor gain (or discrete poles).
  % The command is integrated between predictor hits, including changes.
  % Use 'split' as the eighth argument for separate control and measurement
  % ports when connecting to ob_hybrid_loop. The default is 'stacked'.
  % Example: obs = ob_luenberger_observer (-1, 1, 1, 0, 3);
  n = rows (A); m = columns (B); p = rows (C);
  sizes = {[n n], [n m], [p n], [p m]};
  params = {A, B, C, D};
  for k = 1:4
    validateattributes (params{k}, {'numeric'}, ...
                        {'real','finite','nonsparse','nonempty','size',sizes{k}});
    params{k} = double (params{k});
  endfor
  [A, B, C, D] = params{:};
  validateattributes (rate, {'numeric'}, {'real','finite','nonnegative','size',[1 2]});
  transition = A;
  if (strcmp (prediction, 'track-input'))
    if (rate(1) <= rate(2))
      error ('octave_blocks:InvalidClock', 'Input tracking needs a positive period and a smaller offset');
    endif
    transition = expm (A * double (rate(1)));
  elseif (! strcmp (prediction, 'standard'))
    error ('octave_blocks:ObserverPrediction', 'Choose standard or track-input prediction');
  endif
  P = []; Mx = []; recursion = [];
  if (isstruct (L) && ! isfield (L, 'poles'))
    [L, P, Mx, recursion] = noise_gain (transition, C, L, double (rate(1)));
  elseif (isstruct (L))
    L = observer_gain (transition, C, L);
  endif
  validateattributes (L, {'numeric'}, ...
                      {'real','finite','nonsparse','nonempty','size',[n p]});
  L = double (L);
  F = transition - L*C;
  if (! isempty (recursion) && all (rate == 0))
    model = ob_continuous_observer (A, B, C, D, x0, P, recursion);
  elseif (! isempty (recursion))
    if (rate(2) >= rate(1))
      error ('octave_blocks:InvalidClock', 'Observer offset must be less than the period');
    endif
    if (strcmp (prediction, 'track-input'))
      [base, input, held, reset] = interval_response (A, B, C, double (rate));
      recursion.tracking = struct ('model', base, 'input', input, 'held', held, 'reset', reset);
    endif
    model = ob_recursive_observer (transition, B, C, D, x0, double (rate), P, recursion);
  elseif (strcmp (prediction, 'track-input'))
    model = tracked_predictor (A, B, C, D, L, F, x0, double (rate));
  elseif (all (rate == 0))
    model = ob_state_space (F, [B - L*D, L], eye (n), zeros (n, m+p), x0);
  else
    model = ob_discrete_state_space (F, [B - L*D, L], eye (n), zeros (n, m+p), ...
                                     rate(1), x0, rate(2));
  endif
  if (isempty (recursion) && ! isempty (Mx))
    model = current_estimate (model, C, D, Mx, x0, double (rate));
  endif
  model.port_shapes = {[m+p 1]};
  if (strcmp (ports, 'split'))
    estimator = model;
    model = ob_builder_block ();
    [model, u] = ob_builder_block (model, 'Inport', 1, 'Command', .08, .25);
    [model, y] = ob_builder_block (model, 'Inport', 2, 'Measurement', .08, .75);
    [model, stacked] = ob_builder_block (model, 'Subsystem', ob_mux ([m p]), ...
                                        'Stack inputs', .36, .5, [u y]);
    sources = stacked;
    if (isfield (recursion, 'alternate'))
      [model, blend] = ob_builder_block (model, 'Inport', 3, 'Noise blend', .36, .85);
      sources = [stacked blend];
    endif
    [model, state] = ob_builder_block (model, 'Subsystem', estimator, ...
                                      'Observer', .65, .5, sources);
    model = ob_builder_block (model, 'Outport', 1, 'Estimate', .92, .5, state);
    model.port_shapes = {[m 1], [p 1]};
  elseif (! strcmp (ports, 'stacked'))
    error ('octave_blocks:ObserverPorts', 'Choose stacked or split observer ports');
  endif
  if (isfield (recursion, 'alternate')), model.port_shapes{end+1} = [1 1]; endif
endfunction

function [model, u, held, reset] = interval_response (A, B, C, rate)
  % Integrate z' = A*z + B*u - K*z[k]. The held feedback removes
  % Gamma*K*z[k] from the next sample. Add that same term to the
  % discrete correction so the sum has the original predictor dynamics.
  n = rows (A);
  p = rows (C);
  [Ad, Gamma] = ob_c2d_state_space (A, eye(n), eye(n), zeros(n), rate(1));
  % A full-period oscillation can make Gamma singular. Do not amplify
  % roundoff in directions that a held input cannot reliably reach.
  K = pinv (Gamma, sqrt (eps) * max (rate(1), norm (Gamma))) * Ad;
  reset = Gamma*K;
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'Command and measurement', .06, .5);
  [model, z] = ob_builder_block (model, 'Integrator', zeros(n,1), 'Interval response', .27, .2);
  [model, held] = ob_builder_block (model, 'Rate Transition', zeros(n,1), 'Sample response', .43, .2, z);
  [model, drive] = ob_builder_block (model, 'Gain', [B zeros(n,p)], 'Drive', .15, .42, u);
  [model, dynamics] = ob_builder_block (model, 'Gain', A, 'Dynamics', .27, .06, z);
  [model, feedback] = ob_builder_block (model, 'Gain', -K, 'Remove history', .43, .06, held);
  [model, drift] = ob_builder_block (model, 'Sum', [], 'Corrected dynamics', .15, .06, [dynamics feedback]);
  [model, rhs] = ob_builder_block (model, 'Sum', [], 'Derivative', .15, .2, [drive drift]);
  model.edges(end+1,:) = [rhs 1 z 1];
endfunction

function model = tracked_predictor (A, B, C, D, L, F, x0, rate)
  [model, u, held, reset] = interval_response (A, B, C, rate);
  n = rows (A);
  correction = ob_discrete_state_space (F, eye (n), eye (n), zeros (n), ...
                                         rate(1), x0, rate(2));
  [model, adjustment] = ob_builder_block (model, 'Gain', reset-L*C, 'Response correction', .43, .48, held);
  [model, measured] = ob_builder_block (model, 'Gain', [-L*D L], 'Measured correction', .24, .8, u);
  [model, residual] = ob_builder_block (model, 'Sum', [], 'Residual', .56, .75, [measured adjustment]);
  [model, d] = ob_builder_block (model, 'Subsystem', correction, 'Predictor', .7, .75, residual);
  [model, state] = ob_builder_block (model, 'Sum', [], 'Estimate', .8, .2, [held d]);
  model = ob_builder_block (model, 'Outport', 1, 'State', .95, .2, state);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(held,:) = rate;
endfunction

function model = current_estimate (prior, C, D, Mx, x0, rate)
  % Correct only the output. The predictor already applies L to the
  % innovation when advancing its internal state at this same hit.
  n = columns (C);
  if (isempty (x0)), x0 = zeros (n, 1); endif
  model = ob_builder_block ();
  [model, u] = ob_builder_block (model, 'Inport', 1, 'Command and measurement', .07, .5);
  [model, x] = ob_builder_block (model, 'Subsystem', prior, 'Predictor', .28, .25, u);
  [model, a] = ob_builder_block (model, 'Gain', eye(n)-Mx*C, 'Prior contribution', .48, .25, x);
  [model, b] = ob_builder_block (model, 'Gain', [-Mx*D Mx], 'Measurement contribution', .48, .75, u);
  [model, sum_id] = ob_builder_block (model, 'Sum', [], 'Corrected estimate', .65, .5, [a b]);
  [model, held] = ob_builder_block (model, 'Rate Transition', double(x0), 'Sample estimate', .8, .5, sum_id);
  model = ob_builder_block (model, 'Outport', 1, 'State', .95, .5, held);
  model.sample_times = zeros (numel (model.blocks), 2);
  model.sample_times(held,:) = rate;
endfunction

function [L, P, Mx, recursion] = noise_gain (A, C, design, period)
  recursion = [];
  if (! isscalar (design) || ! all (isfield (design, {'Q','R'})) ...
      || ! isempty (setdiff (fieldnames (design), {'Q','R','G','H','N','type','P0','alternate'})))
    error ('octave_blocks:ObserverDesign', 'Supply Q and R with optional G, H, N, P0, alternate and type for Kalman design');
  endif
  if (isfield (design, 'alternate') && ! isfield (design, 'P0'))
    error ('octave_blocks:ObserverDesign', 'A noise blend input requires P0');
  endif
  if (! isfield (design, 'type')), design.type = 'delayed'; endif
  if (! ischar (design.type) || ! any (strcmp (design.type, {'current','delayed'})))
    error ('octave_blocks:ObserverDesign', 'Choose current or delayed Kalman estimation');
  endif
  if (strcmp (design.type, 'current') && period == 0)
    error ('octave_blocks:ObserverDesign', 'Current estimation requires a positive sample period');
  endif
  n = rows (A); p = rows (C); q = rows (design.Q);
  if (! isfield (design, 'G')), design.G = eye (n); endif
  if (! isfield (design, 'H')), design.H = zeros (p, q); endif
  if (! isfield (design, 'N')), design.N = zeros (q, p); endif
  params = {design.Q, design.R, design.G, design.H, design.N};
  dims = {[q q], [p p], [n q], [p q], [q p]};
  for k = 1:numel (params)
    validateattributes (params{k}, {'numeric'}, ...
                        {'real','finite','nonsparse','nonempty','size',dims{k}});
    params{k} = double (params{k});
  endfor
  [Q, R, G, H, N] = params{:};
  joint = [Q N; N.' R];
  if (! issymmetric (joint) || any (diag (joint) < 0) ...
      || min (eig (joint)) < -rows (joint)*eps (norm (joint)))
    error ('octave_blocks:ObserverDesign', 'Joint noise covariance must be symmetric positive semidefinite');
  endif
  V = [H eye(p)] * joint * [H eye(p)].';
  [~, flag] = chol (V);
  if (flag)
    error ('octave_blocks:ObserverDesign', 'Effective measurement covariance must be positive definite');
  endif
  if (isfield (design, 'P0'))
    validateattributes (design.P0, {'numeric'}, {'real','finite','nonsparse','size',[n n]});
    P = double (design.P0);
    if (! issymmetric (P) || any (diag (P) < 0) || min (eig (P)) < -n*eps (norm (P)))
      error ('octave_blocks:ObserverDesign', 'P0 must be symmetric positive semidefinite');
    endif
    S = G*(Q*H.'+N);
    if (period == 0)
      L = (P*C.' + S) / V;
    else
      L = (A*P*C.' + S) / (C*P*C.' + V);
    endif
    recursion = struct ('W', G*Q*G.', 'S', S, 'V', V, 'current', strcmp (design.type, 'current'));
    if (isfield (design, 'alternate'))
      other = design.alternate;
      if (! isstruct (other) || ! isscalar (other) || ! all (isfield (other, {'Q','R'})) ...
          || ! isempty (setdiff (fieldnames (other), {'Q','R','N'})))
        error ('octave_blocks:ObserverDesign', 'Alternate noise requires Q and R with optional N');
      endif
      other.P0 = P;
      other.G = G;
      other.H = H;
      [~, ~, ~, second] = noise_gain (A, C, other, period);
      recursion.alternate = second;
    endif
  elseif (! exist ('kalman', 'file'))
    error ('octave_blocks:ObserverDesign', 'Kalman design needs pkg load control or a numeric gain');
  else
    [~, L, P] = kalman (ss (A, G, C, H, period), Q, R, N);
  endif
  Mx = [];
  if (strcmp (design.type, 'current'))
    Mx = (P*C.') / (C*P*C.' + V);
  endif
endfunction

function L = observer_gain (A, C, design)
  if (! isscalar (design) || ! isequal (fieldnames (design), {'poles'}))
    error ('octave_blocks:ObserverDesign', 'Supply a scalar structure with only the poles field');
  endif
  n = rows (A);
  validateattributes (design.poles, {'numeric'}, {'vector','finite','nonsparse','numel',n});
  poles = double (design.poles(:));
  if (! isequal (sort (poles), sort (conj (poles))))
    error ('octave_blocks:ObserverDesign', 'Complex observer poles must form conjugate pairs');
  endif
  if (! exist ('place', 'file'))
    error ('octave_blocks:ObserverDesign', ...
           'Observer pole placement needs the control package. Run pkg load control or supply a numeric gain');
  endif
  % Dual state feedback. Resolve the gain once, before simulation or export.
  [K, info] = place (A.', C.', poles);
  if (info.nap != n || info.nup != 0)
    error ('octave_blocks:ObserverDesign', 'Cannot assign every observer pole. Check observability of (A,C)');
  endif
  L = K.';
endfunction
