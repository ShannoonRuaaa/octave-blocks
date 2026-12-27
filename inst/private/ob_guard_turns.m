function turns = ob_guard_turns (blocks, sources, steps, slots, guards, tables, t, h, x, dense)
  % A table is affine only between knots. Probe each knot and look
  % for extrema of the combined expression inside each smooth piece.
  if (isempty (tables))
    turns = piece_turns (blocks,sources,steps,slots,guards,t,h,x,dense,0,1);
    return;
  endif
  knots = []; sides = [];
  for id = tables
    signal = blocks(id).value;
    times = signal.t(:);
    offset = 0;
    if (strcmp (signal.method,'delay')), offset = signal.params.delay; endif
    first = lookup (times,t-offset)+1; last = lookup (times,t+h-offset);
    inside = times(first:last) + offset;
    knots = [knots; inside];
    if (strcmp (signal.method,'delay'))
      % The initial output still holds exactly at start + delay.
      boundary = signal.history.start + offset;
      if (boundary >= t && boundary < t+h)
        knots(end+1,1) = boundary;
        sides(end+1,1) = boundary + 8*eps (max (abs (boundary),abs (h)));
      endif
    elseif (strcmp (signal.method,'zoh'))
      % A smooth root can precede a jump back to the original sign.
      % Probe just before the jump as well as the new held value.
      before = inside - 8*eps (max (abs (inside),abs (h)));
      sides = [sides; before(before > t)];
    endif
  endfor
  cuts = unique ([t; knots; t+h]);
  probes = cell (1,numel (cuts));
  probes{1} = ([cuts(2:end-1); sides]-t)/h;
  for j = 1:numel(cuts)-1
    lo = (cuts(j)-t)/h; hi = (cuts(j+1)-t)/h;
    if (hi <= lo), continue; endif
    for id = tables
      signal = blocks(id).value;
      % Use the outgoing value at the start and the incoming value
      % at the end. The scheduler reads the exact sample at the jump.
      if (isfield (signal,'zero_after')), signal.flow_read = true; endif
      if (strcmp (signal.method,'delay'))
        if (cuts(j+1) <= signal.history.start + signal.params.delay)
          blocks(id).coefficients = signal.params.initial;
          continue;
        endif
        start = cuts(j);
        if (start == signal.history.start + signal.params.delay)
          start += eps (start);
        endif
        a = ob_delay_output (signal.params,signal.history,start,false,true);
        b = ob_delay_output (signal.params,signal.history,cuts(j+1),false,true);
      else
        a = ob_input_value (signal,cuts(j));
        if (strcmp (signal.method,'zoh'))
          blocks(id).coefficients = a;
          continue;
        endif
        b = ob_input_value (signal,cuts(j+1),true);
      endif
      slope = (b-a)/(hi-lo);
      blocks(id).coefficients = [a-lo*slope slope];
    endfor
    extra = piece_turns (blocks,sources,steps,slots,guards,t,h,x,dense,lo,hi);
    probes{j+1} = extra(:);
  endfor
  turns = reshape (unique (vertcat (probes{:})), 1, []);
endfunction

function turns = piece_turns (blocks,sources,steps,slots,guards,t,h,x,dense,lo,hi)
  % Ascending powers of the normalized step coordinate z in [0,1].
  % Critical points partition a polynomial into monotone intervals.
  % They are probes only. The runtime checks the actual control signs.
  turns = [];
  p = cell (size (slots));
  for id = steps(:)'
    src = sources{id};
    switch blocks(id).type
      case 'Time'
        a = [t h];
      case {'External Input','Transport Delay'}
        a = blocks(id).coefficients;
      case 'Integrator'
        row = slots(id);
        a = [x(row) dense(row,:)];
      case 'Constant'
        a = double (blocks(id).value);
      case {'Inport','Outport'}
        a = p{src};
      case 'Gain'
        a = double (blocks(id).value) * p{src};
      case 'Sum'
        a = p{src(1)}; b = p{src(2)};
        if (numel (a) < numel (b)), a(end+1:numel(b)) = 0; endif
        a(1:numel(b)) += b;
      case {'Product','Function'}
        a = conv (p{src(1)},p{src(2)});
    endswitch
    % Bound polynomial growth under repeated squaring. Unsupported
    % expressions retain the endpoint sign check.
    if (isempty (a) || numel (a) > 33 || any (! isfinite (a))), return; endif
    p{id} = a;
  endfor
  for id = guards
    a = p{id};
    if (numel (a) < 3), continue; endif
    % Normalize before differentiating to keep large but finite controls
    % in range. Roundoff in high powers can otherwise dominate the
    % companion matrix even though z never exceeds one.
    scale = max (abs (a(2:end)));
    if (scale == 0), continue; endif
    slope = (1:numel(a)-1) .* (a(2:end)/scale);
    % Skip the eigenvalue solve if the derivative cannot change sign.
    if (abs (slope(1)) >= sum (abs (slope(2:end)))), continue; endif
    last = find (abs (slope) > eps (max (abs (slope))), 1, 'last');
    z = roots (slope(last:-1:1));
    z = real (z(imag (z) == 0));
    turns = [turns; z(z > lo & z < hi)];
  endfor
  turns = unique (turns(:))';
endfunction
