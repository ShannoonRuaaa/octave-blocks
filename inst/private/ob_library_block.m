function value = ob_library_block (kind, p, E)
  % VALUE = ob_library_block (KIND, P, E)
  % The body of a command-API library block in the R2026b profile, where the
  % native builder of ob_simulink/realize takes scalar parameters only, works
  % for scalar signals only or follows another rule than Simulink. [] leaves
  % the block to the native builder. P holds the parameter texts and E(FIELD)
  % evaluates one of them.
  %
  % The bodies combine signals element by element, so they work for every
  % shape: ob_expand_initial_outputs gives scalar states and constants the
  % width of the signal. Blocks whose metadata has the kind MajorStep hold
  % their input during a solver step; ob_simulink/settle_major_steps gives
  % them their clock. SteppedBacklash is the body of a Backlash for a fixed-step
  % solver with minor stages, which start from the output of the last step.
  value = [];
  switch (kind)
    case 'Derivative'
      coefficient = E ('CoefficientInTFapproximation');
      if (! isnumeric (coefficient) || ! isscalar (coefficient) || ! isreal (coefficient) || ! (coefficient > 0))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: Derivative CoefficientInTFapproximation must be a positive scalar or inf');
      endif
      value = derivative ();
    case 'RateLimiter', value = rate_limiter (p, E);
    case 'Relay', value = relay (E);
    case 'SteppedBacklash', value = stepped_backlash (E);
    case 'WrapToZero'
      threshold = number (E, 'Threshold');
      if (isscalar (threshold)), return; endif
      B = @ob_builder_block;
      [value, u] = B (B (), 'Inport', 1, 'u', .1, .5);
      [value, limit] = B (value, 'Constant', threshold, 'Threshold', .1, .8);
      [value, zero] = B (value, 'Constant', 0, 'Zero', .5, .2);
      [value, room] = B (value, 'Function', [], 'minus', .4, .7, [limit u]);
      [value, y] = B (value, 'Switch', 0, 'Wrap', .7, .5, [u room zero]);
      value = B (value, 'Outport', 1, 'y', .9, .5, y);
    case 'Switch'
      if (strcmp (strrep (p.Criteria, ' ', ''), 'u2~=0')), return; endif
      threshold = number (E, 'Threshold');
      if (isscalar (threshold)), return; endif
      value = threshold_switch (threshold, strcmp (strrep (p.Criteria, ' ', ''), 'u2>=Threshold'));
    case 'Fcn'
      token = regexp (strtrim (p.Expr), '^([A-Za-z]\w*)\s*\(\s*u\s*\)$', 'tokens', 'once');
      if (! isempty (token)), value = first_element (token{1}); endif
    case 'SineWaveFunction'
      names = {'Amplitude', 'Bias', 'Frequency', 'Phase'};
      numbers = cellfun (@(field) number (E, field), names, 'UniformOutput', false);
      if (all (cellfun (@isscalar, numbers))), return; endif
      B = @ob_builder_block;
      [value, u] = B (B (), 'Inport', 1, 'u', .05, .5);
      ids = zeros (1, 4);
      for k = 1:4, [value, ids(k)] = B (value, 'Constant', numbers{k}, names{k}, .2, .2 * k); endfor
      [value, y] = B (value, 'Function', [], 'times', .35, .5, [ids(3) u]);
      [value, y] = B (value, 'Sum', [], 'Argument', .45, .5, [y ids(4)]);
      [value, y] = B (value, 'Function', [], 'sin', .55, .5, y);
      [value, y] = B (value, 'Function', [], 'times', .7, .5, [ids(1) y]);
      [value, y] = B (value, 'Sum', [], 'Biased', .8, .5, [y ids(2)]);
      value = B (value, 'Outport', 1, 'y', .95, .5, y);
    case 'IntervalTest'
      lower = number (E, 'lowlimit'); upper = number (E, 'uplimit');
      if (isscalar (lower) && isscalar (upper) && lower <= upper), return; endif
      left = {'>', '>='}{1 + is_on(p.IntervalClosedLeft)}; right = {'<', '<='}{1 + is_on(p.IntervalClosedRight)};
      B = @ob_builder_block;
      [value, u] = B (B (), 'Inport', 1, 'u', .1, .5);
      [value, above] = B (value, 'Subsystem', ob_compare_to_constant (left, lower), 'Lower', .4, .7, u);
      [value, below] = B (value, 'Subsystem', ob_compare_to_constant (right, upper), 'Upper', .4, .3, u);
      [value, y] = B (value, 'Function', [], 'times', .7, .5, [above below]);
      value = B (value, 'Outport', 1, 'y', .9, .5, y);
    case {'TransferFcnFirstOrder', 'TransferFcnLeadOrLag', 'TransferFcnRealZero'}
      value = first_order (kind, p, E);
    case 'TappedDelay', value = tapped_delay (p, E);
    case 'PreLookup', value = prelookup (p, E);
    case {'TransferFcn', 'DiscreteTransferFcn', 'DiscreteFilter'}, value = filter_bank (kind, E);
    case 'TransportDelay', value = transport_delays (E);
    case 'SteppedSecondOrder', value = stepped_second_order (E);
    case 'InterpolationPrelookup', value = interpolation (p, E);
    case 'SecondOrderIntegratorLimited', value = second_order_limited (E);
    case 'ArithShift', value = shift (p, E);
    case 'DeadZone', value = dead_zone (E);
    case 'Lookup2D', value = lookup_2d (p, E);
    case 'IndexVector', value = index_vector (number (E, 'Inputs'));
    case 'MultiPortSwitch'
      if (isequal (E ('Inputs'), 1) && ! strcmpi (p.DataPortOrder, 'Specify indices'))
        value = element_switch (strcmpi (p.DataPortOrder, 'One-based contiguous'));
      endif
    case 'Sum', value = reduction (p.Inputs, '+-');
    case 'Product'
      if (strcmp (p.Multiplication, 'Element-wise(.*)'))
        value = reduction (p.Inputs, '*/');
        if (isempty (value)), value = quotient (p.Inputs); endif
      endif
    case 'ProductOfElements', value = reduction ('*', '*/');
    case 'Assignment', value = assignment (E);
    case 'DotProduct', value = dot_product ();
    case {'Math', 'Trigonometry'}
      if (any (strcmp (p.Operator, {'rem', 'mod', 'hypot', 'atan2'}))), value = two_inputs (p.Operator); endif
    case 'Logic'
      if (isequal (E ('Inputs'), 1) && ! strcmpi (strtrim (p.Operator), 'NOT'))
        % One port combines the elements of a vector.
        value = ob_logical_operator (p.Operator, 1);
        value.input_rule = struct ('kind', 'vector', 'least', 2 - any (strcmpi (strtrim (p.Operator), {'AND', 'OR'})));
      endif
  endswitch
endfunction

function body = threshold_switch (threshold, reached)
  % A Switch with one threshold per element. A control equal to its threshold
  % passes the first input only if REACHED.
  B = @ob_builder_block;
  [body, u1] = B (B (), 'Inport', 1, 'u1', .1, .8);
  [body, u2] = B (body, 'Inport', 2, 'u2', .1, .5);
  [body, u3] = B (body, 'Inport', 3, 'u3', .1, .2);
  [body, limit] = B (body, 'Constant', threshold, 'Threshold', .1, .35);
  if (reached)
    [body, above] = B (body, 'Function', [], 'minus', .4, .5, [u2 limit]);
    data = [u1 above u3];
  else
    [body, above] = B (body, 'Function', [], 'minus', .4, .5, [limit u2]);
    data = [u3 above u1];
  endif
  [body, y] = B (body, 'Switch', 0, 'Switch', .65, .5, data);
  body = B (body, 'Outport', 1, 'Out1', .9, .5, y);
endfunction

function body = first_element (name)
  % In the expression of a Fcn block, u alone is the first element of the input.
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .1, .5);
  [body, first] = B (body, 'Gain', 1, 'First', .4, .5, u);
  body = B (body, 'Outport', 1, 'y', .9, .5, first);
  body.element_index = 1;
  [value, u] = B (B (), 'Inport', 1, 'u', .1, .5);
  [value, first] = B (value, 'Subsystem', body, 'First', .3, .5, u);
  [value, y] = B (value, 'Function', [], name, .6, .5, first);
  body = B (value, 'Outport', 1, 'y', .9, .5, y);
endfunction

function body = dot_product ()
  % Two vectors of the same length, whatever their orientation.
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u1', .1, .65);
  [body, v] = B (body, 'Inport', 2, 'u2', .1, .35);
  [body, u] = B (body, 'Function', [], 'vec', .3, .65, u);
  [body, v] = B (body, 'Function', [], 'vec', .3, .35, v);
  [body, y] = B (body, 'Function', [], 'times', .5, .5, [u v]);
  [body, y] = B (body, 'Function', [], 'sum', .7, .5, y);
  body = B (body, 'Outport', 1, 'y', .9, .5, y);
  body.input_rule = struct ('kind', 'equal');
endfunction

function body = two_inputs (operator)
  if (strcmp (operator, 'atan2')), operator = 'ob_simulink_atan2'; endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u1', .1, .7);
  [body, v] = B (body, 'Inport', 2, 'u2', .1, .3);
  [body, y] = B (body, 'Function', [], operator, .5, .5, [u v]);
  body = B (body, 'Outport', 1, 'y', .9, .5, y);
endfunction

function value = number (E, field)
  value = E (field);
  if (islogical (value)), value = double (value); endif
  if (! isnumeric (value) || ! isreal (value) || isempty (value) || ndims (value) > 2 || any (! isfinite (value(:))))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: %s must be a real finite number, vector or matrix', field);
  endif
  value = full (double (value));
endfunction

function yes = is_on (text)
  yes = strcmpi (text, 'on');
endfunction

function rate = block_rate (timing)
  rate = [double(timing(:)'), 0](1:2);
  if (! (rate(1) > 0) || ! all (isfinite (rate)) || rate(2) < 0 || rate(2) >= rate(1))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: the sample time must be a positive period T or [T offset]');
  endif
endfunction

function body = mark_major_steps (body, ids)
  % The blocks IDS of a finished body keep their input during a step.
  meta = struct ('BlockType', 'Hidden', 'MaskType', '', 'Kind', 'MajorStep', 'Params', struct ());
  for id = ids, body.blocks(id).simulink = meta; endfor
endfunction

function body = derivative ()
  % The change of the input since the last major step before this time,
  % divided by the time between the two; zero at the first step.
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  [body, t] = B (body, 'Time', [], 'Time', .05, .8);
  [body, now] = B (body, 'Gain', 1, 'Input at step', .2, .5, u);
  [body, clock] = B (body, 'Gain', 1, 'Time of step', .2, .8, t);
  [body, before] = B (body, 'Unit Delay', 0, 'Previous input', .35, .4, now);
  [body, earlier] = B (body, 'Unit Delay', 1e300, 'Previous time', .35, .9, clock);
  [body, one] = B (body, 'Constant', 1, 'One', .4, .99);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .4, .05);
  [body, held] = slope (body, now, before, clock, earlier, one, zero, .5);
  [body, y] = slope (body, u, now, t, clock, one, held, .75);
  body = B (body, 'Outport', 1, 'y', .95, .5, y);
  body = mark_major_steps (body, [now clock]);
endfunction

function [body, y] = slope (body, u, u0, t, t0, one, other, x)
  % (u - u0) / (t - t0), or OTHER where no time has passed.
  B = @ob_builder_block;
  [body, du] = B (body, 'Function', [], 'minus', x, .4, [u u0]);
  [body, dt] = B (body, 'Function', [], 'minus', x, .8, [t t0]);
  [body, divisor] = B (body, 'Switch', realmin, 'Elapsed', x + .05, .8, [dt dt one]);
  [body, ratio] = B (body, 'Function', [], 'rdivide', x + .1, .5, [du divisor]);
  [body, y] = B (body, 'Switch', realmin, 'Slope', x + .15, .5, [ratio dt other]);
endfunction

function body = rate_limiter (p, E)
  rising = number (E, 'RisingSlewLimit'); falling = number (E, 'FallingSlewLimit'); initial = number (E, 'InitialCondition');
  if (any (strcmpi (p.SampleTimeMode, {'inherited', 'continuous'})) == 0)
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Rate Limiter SampleTimeMode must be inherited or continuous');
  elseif (any (rising(:) < 0) || any (falling(:) > 0))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Rate Limiter needs FallingSlewLimit <= 0 <= RisingSlewLimit');
  endif
  timing = double (E ('OctaveSampleTime'));
  body = [];
  B = @ob_builder_block;
  if (timing(1) == -1 && strcmpi (p.SampleTimeMode, 'continuous')), timing = 0; endif
  if (timing(1) == -1)
    % A stand-in that shows the clock of the input to the clock graph.
    [body, u] = B (B (), 'Inport', 1, 'u', .1, .5);
    [body, y] = B (body, 'Gain', 1, 'Clock', .5, .5, u);
    body = B (body, 'Outport', 1, 'y', .9, .5, y);
    return;
  elseif (timing(1) > 0)
    if (isscalar (rising) && isscalar (falling) && isscalar (initial)), return; endif
    rate = block_rate (timing);
    [body, u] = B (B (), 'Inport', 1, 'u', .1, .5);
    [body, before] = B (body, 'Unit Delay', initial, 'Previous output', .3, .3);
    [body, up] = B (body, 'Constant', rising * rate(1), 'Rise', .3, .7);
    [body, down] = B (body, 'Constant', falling * rate(1), 'Fall', .3, .9);
    [body, y] = limited_step (body, u, before, up, down, .4);
    body.edges(end+1,:) = [y 1 before 1];
    [body, port] = B (body, 'Outport', 1, 'y', .95, .5, y);
    body.sample_times = zeros (numel (body.blocks), 2);
    body.sample_times(before,:) = rate;
    body = ob_hold_builder_output (body, port, initial, rate);
    return;
  endif
  % Follow the input of the first step; then move from the output of the
  % last major step, at the time of every solver stage.
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  [body, t] = B (body, 'Time', [], 'Time', .05, .8);
  [body, now] = B (body, 'Gain', 1, 'Input at step', .15, .5, u);
  [body, clock] = B (body, 'Gain', 1, 'Time of step', .15, .8, t);
  [body, before] = B (body, 'Unit Delay', 0, 'Previous output', .25, .3);
  [body, earlier] = B (body, 'Unit Delay', 0, 'Previous time', .25, .8, clock);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .25, .05);
  [body, started] = B (body, 'Unit Delay', 1, 'First step', .35, .1, zero);
  [body, up] = B (body, 'Constant', rising, 'Rise', .25, .9);
  [body, down] = B (body, 'Constant', falling, 'Fall', .25, .99);
  [body, held] = limited_slope (body, now, before, clock, earlier, up, down, .3);
  [body, held] = B (body, 'Switch', .5, 'Output at step', .6, .4, [now started held]);
  body.edges(end+1,:) = [held 1 before 1];
  [body, y] = limited_slope (body, u, held, t, clock, up, down, .65);
  body = B (body, 'Outport', 1, 'y', .98, .5, y);
  body = mark_major_steps (body, [now clock]);
endfunction

function [body, y] = limited_slope (body, u, y0, t, t0, up, down, x)
  B = @ob_builder_block;
  [body, dt] = B (body, 'Function', [], 'minus', x, .8, [t t0]);
  [body, up] = B (body, 'Function', [], 'times', x + .05, .7, [up dt]);
  [body, down] = B (body, 'Function', [], 'times', x + .05, .9, [down dt]);
  [body, y] = limited_step (body, u, y0, up, down, x + .1);
endfunction

function [body, y] = limited_step (body, u, y0, up, down, x)
  % Y0 plus the change to U, kept between DOWN and UP.
  B = @ob_builder_block;
  [body, change] = B (body, 'Function', [], 'minus', x, .5, [u y0]);
  [body, change] = B (body, 'Function', [], 'min', x + .05, .5, [change up]);
  [body, change] = B (body, 'Function', [], 'max', x + .1, .5, [change down]);
  [body, y] = B (body, 'Sum', [], 'Output', x + .15, .5, [y0 change]);
endfunction

function body = relay (E)
  on = number (E, 'OnSwitchValue'); off = number (E, 'OffSwitchValue');
  high = number (E, 'OnOutputValue'); low = number (E, 'OffOutputValue');
  body = [];
  if (isscalar (on) && isscalar (off) && isscalar (high) && isscalar (low)), return; endif
  if ((isscalar (on) || isscalar (off) || numel (on) == numel (off)) && any (off(:) > on(:)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Relay OffSwitchValue must not exceed OnSwitchValue');
  endif
  timing = double (E ('SampleTime'));
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  [body, one] = B (body, 'Constant', 1, 'One', .2, .9);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .2, .1);
  [body, state] = B (body, 'Unit Delay', 0, 'State', .35, .3);
  [body, off] = B (body, 'Constant', off, 'Off value', .1, .3);
  [body, on] = B (body, 'Constant', on, 'On value', .1, .7);
  [body, below] = B (body, 'Function', [], 'minus', .25, .3, [off u]);
  [body, next] = B (body, 'Switch', 0, 'Off', .45, .4, [zero below state]);
  [body, above] = B (body, 'Function', [], 'minus', .25, .7, [u on]);
  [body, next] = B (body, 'Switch', 0, 'On', .6, .5, [one above next]);
  body.edges(end+1,:) = [next 1 state 1];
  [body, high] = B (body, 'Constant', high, 'On output', .65, .8);
  [body, minus] = B (body, 'Constant', low, 'Off output', .65, .2);
  [body, y] = B (body, 'Switch', .5, 'Output', .8, .5, [high next minus]);
  [body, port] = B (body, 'Outport', 1, 'y', .95, .5, y);
  rate = [0 0];
  if (timing(1) > 0), rate = block_rate (timing); endif
  body.sample_times = zeros (numel (body.blocks), 2);
  body.sample_times(state,:) = rate;
  % The output keeps its value between two steps of the solver.
  body = ob_hold_builder_output (body, port, low, rate);
endfunction

function body = stepped_backlash (E)
  half = number (E, 'BacklashWidth') / 2;
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  [body, held] = B (body, 'Gain', 1, 'Input at step', .15, .5, u);
  [body, state] = B (body, 'Unit Delay', number (E, 'InitialOutput'), 'Previous output', .3, .2);
  [body, half] = B (body, 'Constant', half, 'Half width', .05, .9);
  [body, last] = play (body, held, state, half);
  body.edges(end+1,:) = [last 1 state 1];
  [body, y] = play (body, u, last, half);
  body = B (body, 'Outport', 1, 'y', .95, .5, y);
  body = mark_major_steps (body, held);
endfunction

function [body, y] = play (body, u, y, half)
  % Y moved by the least amount that keeps it within HALF of U.
  B = @ob_builder_block;
  [body, limit] = B (body, 'Sum', [], 'Upper', .5, .2, [u half]);
  [body, y] = B (body, 'Function', [], 'min', .6, .5, [y limit]);
  [body, limit] = B (body, 'Function', [], 'minus', .5, .8, [u half]);
  [body, y] = B (body, 'Function', [], 'max', .7, .5, [y limit]);
endfunction

function body = first_order (kind, p, E)
  % y = pole * (previous y) + gain * u - zero * (previous u)
  B = @ob_builder_block;
  body = [];
  pole = 0; zero = 0; gain = 1; y0 = 0; u0 = 0;
  switch (kind)
    case 'TransferFcnFirstOrder'
      pole = number (E, 'PoleZ'); y0 = number (E, 'ICPrevOutput'); gain = 1 - pole;
      if (isscalar (pole) && isscalar (y0)), return; endif
    case 'TransferFcnLeadOrLag'
      pole = number (E, 'PoleZ'); zero = number (E, 'ZeroZ'); y0 = number (E, 'ICPrevOutput');
      if (isfield (p, 'ICPrevInput')), u0 = number (E, 'ICPrevInput'); endif
      if (! isscalar (pole) || ! isscalar (zero))
        error ('ob_simulink:InvalidParameter', 'ob_simulink: PoleZ and ZeroZ of a Transfer Fcn Lead or Lag block must be scalars');
      elseif (isscalar (y0) && isequal (u0, 0)), return; endif
    case 'TransferFcnRealZero'
      zero = number (E, 'ZeroZ'); u0 = number (E, 'ICPrevInput');
      if (isscalar (zero) && isscalar (u0)), return; endif
  endswitch
  rate = block_rate (E ('SampleTime'));
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  states = [];
  y = u;
  if (! isequal (gain, 1))
    [body, factor] = B (body, 'Constant', gain, 'Gain', .1, .3);
    [body, y] = B (body, 'Function', [], 'times', .2, .5, [factor u]);
  endif
  if (! isequal (zero, 0))
    [body, before] = B (body, 'Unit Delay', u0, 'Previous input', .2, .8, u);
    [body, factor] = B (body, 'Constant', -zero, 'Minus zero', .2, .95);
    [body, term] = B (body, 'Function', [], 'times', .35, .8, [factor before]);
    [body, y] = B (body, 'Sum', [], 'With zero', .5, .5, [y term]);
    states(end+1) = before;
  endif
  if (! isequal (pole, 0))
    [body, before] = B (body, 'Unit Delay', y0, 'Previous output', .5, .2);
    [body, factor] = B (body, 'Constant', pole, 'Pole', .5, .05);
    [body, term] = B (body, 'Function', [], 'times', .65, .2, [factor before]);
    [body, y] = B (body, 'Sum', [], 'With pole', .75, .5, [y term]);
    body.edges(end+1,:) = [y 1 before 1];
    states(end+1) = before;
  endif
  [body, port] = B (body, 'Outport', 1, 'y', .95, .5, y);
  body.sample_times = zeros (numel (body.blocks), 2);
  body.sample_times(states,:) = repmat (rate, numel (states), 1);
  body = ob_hold_builder_output (body, port, 0, rate);
endfunction

function body = tapped_delay (p, E)
  count = number (E, 'NumDelays'); initial = number (E, 'vinit');
  if (! isscalar (count) || count < 1 || count != fix (count))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Tapped Delay NumDelays must be a positive integer');
  elseif (! isscalar (initial) && (! isvector (initial) || numel (initial) != count))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Tapped Delay vinit must be a scalar or have one element per delay');
  elseif (! any (strcmpi (p.DelayOrder, {'Oldest', 'Newest'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Tapped Delay DelayOrder must be Oldest or Newest');
  endif
  current = isfield (p, 'includeCurrent') && is_on (p.includeCurrent);
  rate = block_rate (E ('samptime'));
  if (isscalar (initial)), initial = repmat (initial, 1, count); endif
  oldest = strcmpi (p.DelayOrder, 'Oldest');
  % One initial value per output element, in the order of the output.
  if (oldest), initial = initial(end:-1:1); endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  taps = u;
  for k = 1:count
    [body, taps(k+1)] = B (body, 'Unit Delay', initial(k), sprintf ('D%d', k), .1 + .6 * k / count, .5, taps(k));
  endfor
  states = taps(2:end);
  if (! current), taps(1) = []; endif
  if (oldest), taps = fliplr (taps); endif
  y = taps(1);
  if (numel (taps) > 1)
    [body, y] = B (body, 'Subsystem', ob_mux (ones (1, numel (taps))), 'Mux', .85, .5, taps);
  endif
  [body, port] = B (body, 'Outport', 1, 'y', .95, .5, y);
  body.sample_times = zeros (numel (body.blocks), 2);
  body.sample_times(states,:) = repmat (rate, count, 1);
  if (current), body = ob_hold_builder_output (body, port, zeros (count + 1, 1), rate); endif
  body.scalar_inputs = 1;
endfunction

function body = prelookup (p, E)
  points = number (E, 'BreakpointsData');
  method = 'Clip';
  if (isfield (p, 'ExtrapMethod')), method = p.ExtrapMethod; endif
  if (! isvector (points) || numel (points) < 2 || any (diff (points(:)) <= 0))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Prelookup BreakpointsData must be a strictly increasing vector');
  elseif (! any (strcmpi (method, {'Clip', 'Linear'})))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Prelookup ExtrapMethod must be Clip or Linear');
  endif
  body = [];
  if (strcmpi (method, 'Clip')), return; endif
  last = numel (points) - 1;
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  [body, position] = B (body, 'Subsystem', ob_lookup_table_1d (points, 0:last, 'linear'), 'Position', .25, .5, u);
  [body, index] = B (body, 'Function', [], 'floor', .45, .7, position);
  [body, index] = B (body, 'Saturation', [0 last-1], 'Interval', .6, .7, index);
  [body, fraction] = B (body, 'Function', [], 'minus', .75, .3, [position index]);
  body = B (body, 'Outport', 1, 'k', .95, .7, index);
  body = B (body, 'Outport', 2, 'f', .95, .3, fraction);
endfunction

function body = interpolation (p, E)
  table = number (E, 'Table');
  dimensions = 1; method = 'Clip';
  if (isfield (p, 'NumberOfTableDimensions'))
    dimensions = number (E, 'NumberOfTableDimensions'); method = p.ExtrapMethod;
    if (! any (strcmpi (p.InterpMethod, {'Linear point-slope', 'Linear Lagrange', 'Linear'})))
      error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Interpolation Using Prelookup supports linear interpolation only');
    endif
  endif
  clip = strcmpi (method, 'Clip');
  if (! clip && ! strcmpi (method, 'Linear'))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Interpolation Using Prelookup ExtrapMethod must be Clip or Linear');
  elseif (! any (isequal (dimensions, 1) || isequal (dimensions, 2)))
    error ('ob_simulink:UnsupportedFeature', 'ob_simulink: Interpolation Using Prelookup supports tables with one or two dimensions');
  elseif (dimensions == 1 && ! isvector (table))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: the Table of Interpolation Using Prelookup must be a vector with NumberOfTableDimensions 1');
  endif
  if (dimensions == 1), table = table(:); endif
  if (any (size (table)(1:dimensions) < 2))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Interpolation Using Prelookup needs at least two table points per dimension');
  endif
  B = @ob_builder_block;
  body = B ();
  weights = cell (1, dimensions);
  ports = zeros (1, 2*dimensions);
  for d = 1:dimensions
    [body, ports(2*d-1)] = B (body, 'Inport', 2*d-1, sprintf ('k%d', d), .05, d / 3);
    [body, ports(2*d)] = B (body, 'Inport', 2*d, sprintf ('f%d', d), .05, d / 3 + .1);
  endfor
  for d = 1:dimensions
    [body, weights{d}] = point_weights (body, ports(2*d-1), ports(2*d), size (table, d), clip);
  endfor
  total = [];
  for i = 1:numel (weights{1})
    if (dimensions == 1)
      [body, term] = B (body, 'Gain', table(i), 'Point', .7, .5, weights{1}(i));
    else
      term = [];
      for j = 1:numel (weights{2})
        [body, point] = B (body, 'Gain', table(i,j), 'Point', .7, .5, weights{2}(j));
        [body, term] = add (body, term, point);
      endfor
      [body, term] = B (body, 'Function', [], 'times', .8, .5, [weights{1}(i) term]);
    endif
    [body, total] = add (body, total, term);
  endfor
  body = B (body, 'Outport', 1, 'y', .95, .5, total);
endfunction

function [body, weights] = point_weights (body, index, fraction, count, clip)
  % The weight of each of COUNT table points for an interval number, which
  % is kept within the table, and the fraction in that interval.
  B = @ob_builder_block;
  if (clip), [body, fraction] = B (body, 'Saturation', [0 1], 'Fraction', .15, .5, fraction); endif
  [body, one] = B (body, 'Constant', 1, 'One', .15, .9);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .15, .1);
  [body, rest] = B (body, 'Function', [], 'minus', .2, .5, [one fraction]);
  weights = zeros (1, count);
  before = []; reached = one;
  for k = 1:count
    % INSIDE is one in interval K, which starts at point K.
    inside = [];
    if (k < count)
      inside = reached;
      if (k < count - 1)
        [body, reached] = B (body, 'Switch', k, 'Reached', .25, .5, [one index zero]);
        [body, inside] = B (body, 'Function', [], 'minus', .3, .5, [inside reached]);
      endif
      [body, lower] = B (body, 'Function', [], 'times', .4, .5, [rest inside]);
    endif
    if (! isempty (before))
      [body, upper] = B (body, 'Function', [], 'times', .4, .7, [fraction before]);
      if (k < count), [body, upper] = B (body, 'Sum', [], 'Weight', .5, .5, [lower upper]); endif
      lower = upper;
    endif
    weights(k) = lower;
    before = inside;
  endfor
endfunction

function [body, total] = add (body, total, term)
  if (isempty (total)), total = term;
  else [body, total] = ob_builder_block (body, 'Sum', [], 'Total', .9, .5, [total term]); endif
endfunction

function [values, v0, x0] = second_order_values (E)
  names = {'ICX', 'ICDXDT', 'LowerLimitX', 'UpperLimitX', 'LowerLimitDXDT', 'UpperLimitDXDT'};
  values = cellfun (E, names, 'UniformOutput', false);
  if (! all (cellfun (@isscalar, values))), values = common_size (values, names); endif
  if (any (values{3}(:) >= values{4}(:)) || any (values{5}(:) >= values{6}(:)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: each lower limit of Integrator, Second-Order Limited must be below the upper one');
  endif
  limited = @(k) min (max (values{k}, values{2*k+1}), values{2*k+2});
  x0 = limited (1); v0 = limited (2);
  for k = 3:6, values{k} = min (max (values{k}, -realmax), realmax); endfor
endfunction

function body = second_order_limited (E)
  % Two limited integrators. Where x is at a limit and dx/dt points beyond
  % it, Simulink resets dx/dt. SteppedSecondOrder does that at the steps of
  % a fixed-step solver; here the time of such a conflict goes to sim.
  [values, v0, x0] = second_order_values (E);
  state = @(initial, k) struct ('initial', initial, 'lower', values{k}, 'upper', values{k+1}, 'reset', 'none');
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'd2x/dt2', .1, .5);
  [body, v] = B (body, 'Limited Integrator', state (v0, 5), 'dx/dt', .4, .5, u);
  [body, x] = B (body, 'Limited Integrator', state (x0, 3), 'x', .65, .6, v);
  body = B (body, 'Outport', 1, 'x', .9, .6, x);
  body = B (body, 'Outport', 2, 'dx/dt', .9, .3, v);
  [body, beyond] = beyond_limits (body, x, v, values{3}, values{4}, realmin);
  body = conflict_time (body, beyond);
endfunction

function [body, yes] = beyond_limits (body, x, slope, low, high, least)
  % One where X is at a limit and SLOPE, from LEAST on, points beyond it.
  B = @ob_builder_block;
  [body, one] = B (body, 'Constant', 1, 'One', .4, .9);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .4, .95);
  [body, opposite] = B (body, 'Gain', -1, 'Opposite', .4, .8, slope);
  [body, low] = B (body, 'Constant', low, 'Lower', .4, .7);
  [body, high] = B (body, 'Constant', high, 'Upper', .4, .6);
  [body, above] = B (body, 'Function', [], 'minus', .5, .6, [x high]);
  [body, below] = B (body, 'Function', [], 'minus', .5, .7, [low x]);
  [body, out] = B (body, 'Switch', least, 'Rising', .5, .65, [one slope zero]);
  [body, above] = B (body, 'Switch', 0, 'At upper limit', .6, .6, [out above zero]);
  [body, out] = B (body, 'Switch', least, 'Falling', .5, .75, [one opposite zero]);
  [body, below] = B (body, 'Switch', 0, 'At lower limit', .6, .7, [out below zero]);
  [body, yes] = B (body, 'Sum', [], 'Beyond', .7, .65, [above below]);
endfunction

function body = conflict_time (body, outside)
  % The time of the last step at which an element of OUTSIDE is positive.
  B = @ob_builder_block;
  [body, outside] = B (body, 'Function', [], 'vec', .7, .95, outside);
  [body, outside] = B (body, 'Function', [], 'max', .7, .95, outside);
  [body, clock] = B (body, 'Time', 0, 'Time', .7, .99);
  [body, never] = B (body, 'Constant', -1e300, 'Never', .7, .99);
  [body, time] = B (body, 'Switch', .5, 'Conflict', .8, .95, [clock outside never]);
  body = B (body, 'Scope', [], 'Conflict time', .9, .95, time);
endfunction

function body = stepped_second_order (E)
  % The two states as free integrators w and z. At each major step the
  % outputs start from limited values, and dx/dt from zero where x is at a
  % limit and dx/dt points beyond it. Between two steps they follow w and z.
  % A state at a limit that is pushed beyond it keeps its value for the
  % whole step; Simulink decides this at the start of the step.
  [values, v0, x0] = second_order_values (E);
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'd2x/dt2', .02, .5);
  [body, now] = B (body, 'Gain', 1, 'Input at step', .08, .9, u);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .08, .05);
  [body, w] = B (body, 'Integrator', v0, 'dx/dt state', .2, .5);
  [body, z] = B (body, 'Integrator', x0, 'x state', .6, .5);
  [body, w0] = B (body, 'Gain', 1, 'dx/dt state at step', .25, .6, w);
  [body, z0] = B (body, 'Gain', 1, 'x state at step', .25, .8, z);
  [body, v_last, v_shift] = shifted (body, w0, 'dx/dt shift', .3, .6);
  [body, x_last, x_shift] = shifted (body, z0, 'x shift', .3, .8);
  [body, x] = clamp (body, x_last, values{3}, values{4}, .4, .8);
  [body, v] = clamp (body, v_last, values{5}, values{6}, .4, .6);
  [body, beyond] = beyond_limits (body, x, v, values{3}, values{4}, realmin);
  [body, v] = B (body, 'Switch', .5, 'dx/dt at step', .5, .6, [zero beyond v]);
  [body, back_v] = B (body, 'Function', [], 'minus', .5, .7, [w0 v]);
  [body, back_x] = B (body, 'Function', [], 'minus', .5, .9, [z0 x]);
  body.edges = [body.edges; back_v 1 v_shift 1; back_x 1 x_shift 1];
  % The input keeps dx/dt at its own limit, or at zero at a limit of x.
  [body, stop] = beyond_limits (body, v, now, values{5}, values{6}, realmin);
  [body, rest] = beyond_limits (body, x, now, values{3}, values{4}, realmin);
  [body, size_v] = B (body, 'Function', [], 'abs', .5, .95, v);
  [body, rest] = B (body, 'Switch', realmin, 'At rest', .6, .95, [zero size_v rest]);
  [body, stop] = B (body, 'Sum', [], 'Keep', .7, .95, [stop rest]);
  [body, slope] = B (body, 'Switch', .5, 'Acceleration', .8, .95, [zero stop u]);
  body.edges(end+1,:) = [slope 1 w 1];
  [body, change] = B (body, 'Function', [], 'minus', .7, .4, [w w0]);
  [body, v_now] = B (body, 'Sum', [], 'dx/dt', .8, .4, [v change]);
  body.edges(end+1,:) = [v_now 1 z 1];
  [body, change] = B (body, 'Function', [], 'minus', .7, .6, [z z0]);
  [body, x_now] = B (body, 'Sum', [], 'x', .8, .6, [x change]);
  body = B (body, 'Outport', 1, 'x', .95, .6, x_now);
  body = B (body, 'Outport', 2, 'dx/dt', .95, .4, v_now);
  body = mark_major_steps (body, [now w0 z0]);
endfunction

function [body, y, shift] = shifted (body, state, name, x, y0)
  B = @ob_builder_block;
  [body, shift] = B (body, 'Unit Delay', 0, name, x, y0);
  [body, y] = B (body, 'Function', [], 'minus', x + .05, y0, [state shift]);
endfunction

function [body, y] = clamp (body, u, low, high, x, y0)
  B = @ob_builder_block;
  [body, limit] = B (body, 'Constant', low, 'Lower', x, y0 - .05);
  [body, y] = B (body, 'Function', [], 'max', x + .02, y0, [u limit]);
  [body, limit] = B (body, 'Constant', high, 'Upper', x, y0 + .05);
  [body, y] = B (body, 'Function', [], 'min', x + .04, y0, [y limit]);
endfunction

function rate = sample_clock (timing)
  % The clock of a discrete block; [0 0] until an inherited one is known.
  rate = [0 0];
  if (isscalar (timing) && any (timing == [-1 0])), return; endif
  rate = block_rate (timing);
endfunction

function body = filter_bank (kind, E)
  % A numerator with several rows gives one output element per row. Initial
  % states belong to the delays of the input divided by the denominator.
  body = [];
  numerator = number (E, 'Numerator'); denominator = number (E, 'Denominator');
  initial = 0; rate = [0 0];
  if (! strcmp (kind, 'TransferFcn')), rate = sample_clock (E ('SampleTime')); endif
  if (strcmp (kind, 'DiscreteFilter')), initial = number (E, 'InitialStates'); endif
  count = rows (numerator);
  if (columns (numerator) == 1), count = 1; endif
  if (! isvector (denominator) || denominator(1) == 0 || (count == 1 && all (initial(:) == 0))), return; endif
  build = @(k) one_filter (kind, numerator(k,:), denominator(:)', initial, rate);
  if (count == 1), body = one_filter (kind, numerator(:)', denominator(:)', initial, rate); return; endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .1, .5);
  parts = zeros (1, count);
  for k = 1:count
    [body, parts(k)] = B (body, 'Subsystem', build (k), sprintf ('Row %d', k), .4, k / (count + 1), u);
  endfor
  [body, y] = B (body, 'Subsystem', ob_mux (count, ones (1, count)), 'Mux', .7, .5, parts);
  body = B (body, 'Outport', 1, 'y', .95, .5, y);
  body.input_rule = struct ('kind', 'width', 'count', 1);
endfunction

function body = one_filter (kind, numerator, denominator, initial, rate)
  if (strcmp (kind, 'TransferFcn')), body = ob_transfer_function (numerator, denominator); return; endif
  if (all (initial(:) == 0)), body = ob_discrete_filter (numerator, denominator, rate(1), 0, rate(2)); return; endif
  order = max (numel (numerator), numel (denominator)) - 1;
  numerator(end+1:order+1) = 0; denominator(end+1:order+1) = 0;
  numerator /= denominator(1); denominator /= denominator(1);
  if (isscalar (initial)), initial = repmat (initial, order, 1);
  elseif (isvector (initial) && numel (initial) == order), initial = initial(:);
  elseif (rows (initial) != order)
    error ('ob_simulink:InvalidParameter', 'ob_simulink: InitialStates needs a scalar, %d elements or %d rows', order, order);
  endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  state = zeros (1, order);
  for k = 1:order, [body, state(k)] = B (body, 'Unit Delay', initial(k,:), sprintf ('State %d', k), .5, k / (order + 1)); endfor
  w = u;
  for k = find (denominator(2:end) != 0)
    [body, term] = B (body, 'Gain', -denominator(k+1), 'Feedback', .35, k / (order + 1), state(k));
    [body, w] = B (body, 'Sum', [], 'Divided input', .2, .5, [w term]);
  endfor
  body.edges = [body.edges; [w, state(1:end-1)](:), ones(order, 1), state(:), ones(order, 1)];
  [body, y] = B (body, 'Gain', numerator(1), 'Direct', .35, .5, w);
  for k = find (numerator(2:end) != 0)
    [body, term] = B (body, 'Gain', numerator(k+1), 'Forward', .65, k / (order + 1), state(k));
    [body, y] = B (body, 'Sum', [], 'Output', .8, .5, [y term]);
  endfor
  [body, port] = B (body, 'Outport', 1, 'y', .95, .5, y);
  body.sample_times = zeros (numel (body.blocks), 2);
  body.sample_times(state,:) = repmat (rate, order, 1);
  if (rate(1) > 0), body = ob_hold_builder_output (body, port, 0, rate); endif
endfunction

function body = transport_delays (E)
  % One delay per element of DelayTime; each keeps its own element.
  body = [];
  delay = E ('DelayTime');
  if (isscalar (delay)), return; endif
  delay = number (E, 'DelayTime');
  values = common_size ({delay, number(E, 'InitialOutput')}, {'DelayTime', 'InitialOutput'});
  if (any (delay(:) < 0))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: each element of DelayTime must be positive or zero');
  endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .05, .5);
  total = [];
  for k = 1:numel (delay)
    place = zeros (size (delay)); place(k) = 1;
    [body, part] = B (body, 'Constant', place, 'Place', .2, k / (numel (delay) + 1));
    [body, y] = B (body, 'Function', [], 'times', .3, k / (numel (delay) + 1), [part u]);
    if (delay(k) > 0)
      [body, y] = B (body, 'Transport Delay', struct ('delay', delay(k), 'initial', values{2}(k) * place), ...
                     sprintf ('Delay %d', k), .5, k / (numel (delay) + 1), y);
    endif
    [body, total] = add (body, total, y);
  endfor
  body = B (body, 'Outport', 1, 'y', .95, .5, total);
endfunction

function values = common_size (values, names)
  % Scalars take the size of the others; vectors pair element by element.
  wide = find (! cellfun (@isscalar, values));
  shape = size (values{wide(1)});
  for k = 1:numel (values)
    value = values{k};
    if (! isnumeric (value) || ! isreal (value) || any (isnan (value(:))))
      error ('ob_simulink:InvalidParameter', 'ob_simulink: %s must be real', names{k});
    elseif (isscalar (value)), values{k} = repmat (double (value), shape);
    elseif (numel (value) == prod (shape) && (isequal (size (value), shape) || (isvector (value) && any (shape == 1))))
      values{k} = reshape (double (value), shape);
    else
      error ('ob_simulink:InvalidParameter', 'ob_simulink: %s and %s have different sizes', names{wide(1)}, names{k});
    endif
  endfor
endfunction

function body = shift (p, E)
  % A shift by N to the right divides by 2^N. Bidirectional shifts to the
  % right by a positive number. Moving the binary point multiplies.
  bits = number (E, 'BitShiftNumber'); point = number (E, 'BinPtShiftNumber');
  if (any (bits(:) != fix (bits(:))) || any (point(:) != fix (point(:))))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Shift Arithmetic needs whole numbers of bits');
  endif
  switch (lower (p.BitShiftDirection))
    case 'left', bits = -bits;
    case {'right', 'bidirectional'}
    otherwise
      error ('ob_simulink:InvalidParameter', 'ob_simulink: Shift Arithmetic BitShiftDirection must be Left, Right or Bidirectional');
  endswitch
  if (! strcmpi (p.BitShiftDirection, 'Bidirectional') && any (abs (bits(:)) != bits(:) * ifelse (strcmpi (p.BitShiftDirection, 'Left'), -1, 1)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Shift Arithmetic needs BitShiftDirection Bidirectional for a negative BitShiftNumber');
  endif
  values = {bits, point};
  if (! (isscalar (bits) && isscalar (point))), values = common_size (values, {'BitShiftNumber', 'BinPtShiftNumber'}); endif
  scale = 2 .^ (values{2} - values{1});
  if (! all (isfinite (scale(:))))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Shift Arithmetic BitShiftNumber is too large');
  endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .1, .5);
  if (isscalar (scale))
    [body, y] = B (body, 'Gain', scale, 'Shift', .5, .5, u);
  else
    [body, factor] = B (body, 'Constant', scale, 'Factor', .3, .8);
    [body, y] = B (body, 'Function', [], 'times', .5, .5, [factor u]);
  endif
  body = B (body, 'Outport', 1, 'y', .9, .5, y);
endfunction

function body = dead_zone (E)
  low = number (E, 'LowerValue'); high = number (E, 'UpperValue');
  body = [];
  if (isscalar (low) && isscalar (high)), return; endif
  values = common_size ({low, high}, {'LowerValue', 'UpperValue'});
  if (any (values{1}(:) > values{2}(:)))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Dead Zone LowerValue must not exceed UpperValue');
  endif
  B = @ob_builder_block;
  [body, u] = B (B (), 'Inport', 1, 'u', .1, .5);
  [body, zero] = B (body, 'Constant', 0, 'Zero', .3, .5);
  [body, limit] = B (body, 'Constant', values{1}, 'Lower', .1, .2);
  [body, below] = B (body, 'Function', [], 'minus', .3, .3, [u limit]);
  [body, below] = B (body, 'Function', [], 'min', .5, .3, [below zero]);
  [body, limit] = B (body, 'Constant', values{2}, 'Upper', .1, .9);
  [body, above] = B (body, 'Function', [], 'minus', .3, .7, [u limit]);
  [body, above] = B (body, 'Function', [], 'max', .5, .7, [above zero]);
  [body, y] = B (body, 'Sum', [], 'Output', .7, .5, [below above]);
  body = B (body, 'Outport', 1, 'y', .9, .5, y);
endfunction

function body = lookup_2d (p, E)
  if (! isequal (E ('NumberOfTableDimensions'), 2))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: 2-D Lookup Table requires NumberOfTableDimensions = 2');
  elseif (! any (strcmpi (p.InterpMethod, {'Linear point-slope', 'Linear Lagrange', 'Linear'})))
    error ('ob_simulink:UnsupportedFeature', 'ob_simulink: 2-D Lookup Table supports only linear interpolation');
  elseif (! any (strcmpi (p.ExtrapMethod, {'Clip', 'Linear'})))
    error ('ob_simulink:UnsupportedFeature', 'ob_simulink: 2-D Lookup Table ExtrapMethod must be Clip or Linear');
  endif
  body = ob_lookup_surface (number (E, 'BreakpointsForDimension1'), number (E, 'BreakpointsForDimension2'), ...
                            number (E, 'Table'), lower (p.ExtrapMethod));
endfunction

function body = index_vector (count)
  % The control counts from zero. A number outside the ports is an error,
  % which sim reports after the run (merge_conflicts).
  if (! isscalar (count) || count < 1 || count != fix (count))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Index Vector Inputs must be a positive integer');
  elseif (count == 1)
    body = element_switch (false);
    return;
  endif
  body = ob_multiport_switch (count, 'Zero-based contiguous');
  B = @ob_builder_block;
  control = 1;
  [body, zero] = B (body, 'Constant', 0, 'No', .5, .95);
  [body, one] = B (body, 'Constant', 1, 'Yes', .5, .99);
  [body, above] = B (body, 'Switch', count, 'Above', .6, .95, [one control zero]);
  [body, below] = B (body, 'Gain', -1, 'Negative', .6, .99, control);
  [body, below] = B (body, 'Switch', 1, 'Below', .65, .99, [one below zero]);
  [body, outside] = B (body, 'Sum', [], 'Outside', .7, .95, [above below]);
  body = conflict_time (body, outside);
endfunction

function body = element_switch (one_based)
  % A switch with one data port selects an element of its vector.
  body = interface (struct ('kind', 'element', 'base', double (one_based), 'width', 0, 'options', {{'start'}}, ...
                            'indices', {{[]}}, 'sizes', 1, 'ports', 1), 2);
endfunction

function body = reduction (inputs, alphabet)
  % A Sum or Product with one input combines all elements of its signal.
  body = [];
  if (isnumeric (inputs)), inputs = num2str (inputs); endif
  signs = strtrim (strrep (inputs, '|', ''));
  if (strcmp (signs, '1')), signs = alphabet(1); endif
  if (numel (signs) != 1 || ! any (signs == alphabet)), return; endif
  body = interface (struct ('kind', 'reduce', 'operation', signs), 1);
endfunction

function body = quotient (inputs)
  % A Product whose first input divides starts from one.
  body = [];
  if (! ischar (inputs)), return; endif
  signs = strtrim (strrep (inputs, '|', ''));
  if (numel (signs) < 2 || signs(1) != '/' || any (! ismember (signs, '*/'))), return; endif
  B = @ob_builder_block;
  body = B ();
  for k = 1:numel (signs), body = B (body, 'Inport', k, sprintf ('In%d', k), .1, k / (numel (signs) + 1)); endfor
  [body, y] = B (body, 'Constant', 1, 'One', .2, .5);
  for k = 1:numel (signs)
    [body, y] = B (body, 'Function', [], {'times', 'rdivide'}{1 + (signs(k) == '/')}, .3 + .5 * k / numel (signs), .5, [y k]);
  endfor
  body = B (body, 'Outport', 1, 'Out1', .95, .5, y);
endfunction

function body = assignment (E)
  index = number (E, 'Indices');
  if (! isvector (index) || any (index != fix (index)) || any (index < 1) || numel (unique (index)) != numel (index))
    error ('ob_simulink:InvalidParameter', 'ob_simulink: Assignment Indices must be different positive integers');
  endif
  body = interface (struct ('kind', 'assign', 'index', index(:)'), 2);
endfunction

function body = interface (spec, inputs)
  % The ports of a block whose body ob_signal_block builds later.
  body = ob_mux (inputs, ones (1, inputs));
  body.signal_spec = spec;
endfunction
